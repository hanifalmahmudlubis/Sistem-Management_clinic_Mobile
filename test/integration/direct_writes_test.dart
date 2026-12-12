@Tags(['integration'])
library;

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/errors.dart';
import 'package:klinikku/data/clinic_repository.dart';
import 'package:klinikku/data/patient_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FactorType, SupabaseClient;

import 'helpers.dart';

/// SQL sebagai postgres di kontainer database lokal (tanpa kunci service_role), hanya untuk menyiapkan fixture.
Future<String> _psql(String sql) async {
  final r = await Process.run('docker', [
    'exec', 'supabase_db_klinikku', 'psql', '-U', 'postgres', '-q', '-A', '-t', '-v', 'ON_ERROR_STOP=1', '-c', sql,
  ]);
  expect(r.exitCode, 0, reason: '${r.stderr}');
  return (r.stdout as String).trim();
}

/// Tulisan yang dilakukan aplikasi langsung ke tabel lewat PostgREST (bukan lewat fungsi database): favorit,
/// tandai notifikasi terbaca, dan profil bebas klinik.
void main() {
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final rnd = Random.secure();
  final password = List.generate(24, (_) => 'abcdefghijkmnpqrstuvwxyz23456789'[rnd.nextInt(32)]).join();
  final ownerEmail = 'crudown$stamp@contoh.test', patientEmail = 'crudpas$stamp@contoh.test';
  final clinicName = 'Klinik Uji Tulis Langsung $stamp';
  late String clinicId;
  SupabaseClient? owner, patient;

  Future<void> cleanup() async {
    await owner?.dispose();
    await patient?.dispose();
    await _psql('''
delete from public.clinics where name = '$clinicName';
delete from auth.users where email in ('$ownerEmail', '$patientEmail');
''');
  }

  setUpAll(() async {
    try {
      clinicId = (await _psql('''
do \$\$
declare
  v_owner uuid := gen_random_uuid(); v_pat uuid := gen_random_uuid(); v_uid uuid; v_email text; v_i int;
begin
  for v_i in 1..2 loop
    v_uid := case v_i when 1 then v_owner else v_pat end;
    v_email := case v_i when 1 then '$ownerEmail' else '$patientEmail' end;
    insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at, confirmation_token, recovery_token,
      email_change, email_change_token_new, email_change_token_current, phone_change, phone_change_token,
      reauthentication_token)
    values (v_uid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', v_email,
      extensions.crypt('$password', extensions.gen_salt('bf')), now(), '{"provider":"email","providers":["email"]}',
      '{}', now(), now(), '', '', '', '', '', '', '', '');
    insert into auth.identities (provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
    values (v_uid::text, v_uid, jsonb_build_object('sub', v_uid::text, 'email', v_email, 'email_verified', true),
      'email', now(), now(), now());
  end loop;
  update public.profiles set role = 'clinic' where id = v_owner;
  update public.profiles set full_name = 'Uji Pasien Crud', phone = '081200000043', consent_at = now() where id = v_pat;
  insert into public.clinics (owner_id, name, kind, address, district, phone, status, license_expires_on)
  values (v_owner, '$clinicName', 'pratama', 'Jl. Contoh Uji Tulis', 'Medan Kota', '0610000096', 'approved', '2099-12-31');
  insert into public.notifications (user_id, title, body) values (v_pat, 'Uji satu', 'x'), (v_pat, 'Uji dua', 'y');
end \$\$;
select id from public.clinics where name = '$clinicName';
''')).split('\n').last.trim();

      patient = newClient();
      await patient!.auth.signInWithPassword(email: patientEmail, password: password);
      owner = newClient();
      await owner!.auth.signInWithPassword(email: ownerEmail, password: password);
      final enroll = await owner!.auth.mfa.enroll(factorType: FactorType.totp, issuer: 'KlinikKu');
      await owner!.auth.mfa.challengeAndVerify(factorId: enroll.id, code: totp(enroll.totp!.secret));
    } catch (_) {
      await cleanup();
      rethrow;
    }
  });

  tearDownAll(cleanup);

  test('pasien: favorit dibuat, dibaca, dan dihapus lewat PostgREST', () async {
    final repo = SupabasePatientRepository(patient!);
    expect(await repo.isFavorite(clinicId), isFalse);
    await repo.setFavorite(clinicId, true);
    await repo.setFavorite(clinicId, true); // ketukan ulang tidak menjadi galat
    expect(await repo.isFavorite(clinicId), isTrue);
    expect((await repo.favorites()).map((c) => c.id), contains(clinicId));
    await repo.setFavorite(clinicId, false);
    expect(await repo.isFavorite(clinicId), isFalse);
  });

  test('pasien: menandai satu lalu semua notifikasi terbaca', () async {
    final repo = SupabasePatientRepository(patient!);
    expect(await repo.unreadNotificationCount(), 2);
    await repo.markNotificationsRead(id: (await repo.notifications()).first.id);
    expect(await repo.unreadNotificationCount(), 1);
    await repo.markNotificationsRead();
    expect(await repo.unreadNotificationCount(), 0);
  });

  test('klinik mengubah deskripsi dan jam buka; pasien tidak bisa mengubahnya', () async {
    final repo = SupabaseClinicRepository(owner!);
    await repo.updateProfile(clinicId, description: 'Deskripsi baru dari pemilik');
    expect((await repo.myClinic())!.description, 'Deskripsi baru dari pemilik');

    Object? error;
    try {
      await SupabaseClinicRepository(patient!).updateProfile(clinicId, description: 'Diretas');
    } catch (e) {
      error = e;
    }
    expect(error, isNotNull, reason: 'nol baris berubah harus dilaporkan sebagai galat');
    expect(toAppException(error!).code, isNotEmpty);
    expect(await _psql("select description from public.clinics where id = '$clinicId'"), 'Deskripsi baru dari pemilik');
  });
}
