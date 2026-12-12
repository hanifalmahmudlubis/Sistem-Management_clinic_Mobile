@Tags(['integration'])
library;

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/errors.dart';
import 'package:klinikku/data/catalog_repository.dart';
import 'package:klinikku/data/patient_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FactorType, PostgrestException, SupabaseClient;

import 'helpers.dart';

/// SQL sebagai postgres di kontainer database lokal (tanpa kunci service_role), hanya untuk fixture dan pembersihan.
Future<String> _psql(String sql) async {
  final r = await Process.run('docker', [
    'exec',
    'supabase_db_klinikku',
    'psql',
    '-U',
    'postgres',
    '-q',
    '-A',
    '-t',
    '-v',
    'ON_ERROR_STOP=1',
    '-c',
    sql,
  ]);
  expect(r.exitCode, 0, reason: '${r.stderr}');
  return (r.stdout as String).trim();
}

void main() {
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final rnd = Random.secure();
  // Password acak per eksekusi, hanya untuk akun uji yang dihapus di akhir.
  final password = List.generate(24, (_) => 'abcdefghijkmnpqrstuvwxyz23456789'[rnd.nextInt(32)]).join();
  final ownerEmail = 'ulown$stamp@contoh.test';
  final patientEmail = 'ulpas$stamp@contoh.test';
  final adminEmail = 'uladm$stamp@contoh.test';
  final clinicName = 'Klinik Uji Ulasan $stamp';
  late String clinicId, apptId;
  SupabaseClient? patientClient, adminClient, guestClient;

  /// Tahan setUp yang gagal di tengah: semuanya dikunci pada `stamp`.
  Future<void> cleanup() async {
    await patientClient?.dispose();
    await adminClient?.dispose();
    await guestClient?.dispose();
    await _psql('''
set session_replication_role = replica;
delete from public.abuse_reports where clinic_id in (select id from public.clinics where name = '$clinicName')
  or review_id in (select r.id from public.reviews r join public.clinics c on c.id = r.clinic_id where c.name = '$clinicName');
delete from public.reviews where clinic_id in (select id from public.clinics where name = '$clinicName');
delete from public.appointments where clinic_id in (select id from public.clinics where name = '$clinicName');
delete from public.doctor_licenses where doctor_id in (select d.id from public.doctors d join public.clinics c on c.id = d.clinic_id where c.name = '$clinicName');
delete from public.doctors where clinic_id in (select id from public.clinics where name = '$clinicName');
delete from public.clinic_licenses where clinic_id in (select id from public.clinics where name = '$clinicName');
delete from public.clinics where name = '$clinicName';
delete from public.audit_logs where target = 'review' and reason = 'Uji integrasi $stamp';
delete from public.profiles where id in (select id from auth.users where email in ('$ownerEmail', '$patientEmail', '$adminEmail'));
delete from auth.users where email in ('$ownerEmail', '$patientEmail', '$adminEmail');
''');
  }

  setUpAll(() async {
    try {
      final out = await _psql('''
do \$\$
declare
  v_owner uuid := gen_random_uuid(); v_pat uuid := gen_random_uuid(); v_adm uuid := gen_random_uuid();
  v_clinic uuid; v_doc uuid; v_i int; v_uid uuid; v_email text;
begin
  for v_i in 1..3 loop
    v_uid := case v_i when 1 then v_owner when 2 then v_pat else v_adm end;
    v_email := case v_i when 1 then '$ownerEmail' when 2 then '$patientEmail' else '$adminEmail' end;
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
  update public.profiles set role = 'admin' where id = v_adm;
  update public.profiles set full_name = 'Siti Aminah', phone = '081200000066', consent_at = now() where id = v_pat;
  insert into public.clinics (owner_id, name, kind, address, district, phone, status, license_expires_on)
  values (v_owner, '$clinicName', 'pratama', 'Jl. Contoh Uji Ulasan', 'Medan Kota', '0610000095', 'approved', '2099-12-31')
  returning id into v_clinic;
  insert into public.clinic_licenses (clinic_id) values (v_clinic);
  insert into public.doctors (clinic_id, name, specialty_id, slot_minutes, status, verified_at)
  values (v_clinic, 'dr. Uji Ulasan', (select min(id) from public.specialties), 30, 'approved', now())
  returning id into v_doc;
  insert into public.doctor_licenses (doctor_id) values (v_doc);
  insert into public.appointments (clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
    status, completed_at)
  values (v_clinic, v_doc, v_pat, 'Siti Aminah', '081200000066', now() - interval '1 hour', now() - interval '30 minutes',
    'completed', now() - interval '20 minutes');
end \$\$;
select c.id || ' ' || a.id from public.clinics c join public.appointments a on a.clinic_id = c.id where c.name = '$clinicName';
''');
      final parts = out.split(' ');
      clinicId = parts[0];
      apptId = parts[1];
      patientClient = newClient();
      await patientClient!.auth.signInWithPassword(email: patientEmail, password: password);
      // Admin: sesi kuat (password + authenticator).
      adminClient = newClient();
      await adminClient!.auth.signInWithPassword(email: adminEmail, password: password);
      final enroll = await adminClient!.auth.mfa.enroll(factorType: FactorType.totp, issuer: 'KlinikKu');
      await adminClient!.auth.mfa.challengeAndVerify(factorId: enroll.id, code: totp(enroll.totp!.secret));
      guestClient = newClient();
    } catch (_) {
      await cleanup(); // setUp gagal di tengah: bersihkan dulu, lalu teruskan galatnya
      rethrow;
    }
  });

  tearDownAll(cleanup);

  test('add_review -> tamu membaca tanpa id dan dengan nama samar -> hide_review menghitung ulang rating', () async {
    final patient = SupabasePatientRepository(patientClient!);
    final guest = SupabaseCatalogRepository(guestClient!);

    await patient.addReview(apptId, 5, 'Dokter ramah dan tepat waktu.');
    // Satu ulasan per janji.
    try {
      await patient.addReview(apptId, 4, 'Lagi');
      fail('Seharusnya gagal');
    } catch (e) {
      expect(toAppException(e).code, 'already_reviewed');
    }

    // Tamu: ulasan terbaca dengan nama samar; nama asli dan nomor telepon tidak ada di mana pun.
    final list = await guest.reviews(clinicId);
    expect(list, hasLength(1));
    expect(list.single.reviewerName, 'S*** A***');
    expect(list.single.rating, 5);
    expect(list.single.body, 'Dokter ramah dan tepat waktu.');
    expect(list.single.toString(), isNot(contains('Siti')));

    // Kolom identitas tidak bisa diminta (select * dan kolom satuan ditolak hak kolom).
    for (final cols in ['*', 'user_id', 'appointment_id', 'created_at', 'hidden_at']) {
      try {
        await guestClient!.from('reviews').select(cols).eq('clinic_id', clinicId);
        fail('Tamu seharusnya tidak bisa memilih $cols');
      } on PostgrestException catch (e) {
        expect(e.code, '42501', reason: cols);
      }
    }
    // Embed dari tabel klinik tidak membuka jalan lain.
    try {
      await guestClient!.from('clinics').select('id, reviews(user_id)').eq('id', clinicId);
      fail('Embed user_id seharusnya ditolak');
    } on PostgrestException catch (e) {
      expect(e.code, '42501');
    }

    final before = await guestClient!.from('clinics').select('rating_avg, rating_count').eq('id', clinicId).single();
    expect((before['rating_avg'] as num).toDouble(), 5.0);
    expect(before['rating_count'], 1);

    // Pengulas melihat ulasannya sendiri (beserta id janji) lewat my_reviews.
    final mine = await patient.myReviews();
    expect(mine.single.appointmentId, apptId);

    // Admin menyembunyikan dengan alasan; rating dihitung ulang dan ulasan hilang dari bacaan tamu.
    try {
      await patientClient!.rpc('hide_review', params: {'p_review': mine.single.id, 'p_reason': 'Uji integrasi $stamp'});
      fail('Pasien seharusnya tidak bisa menyembunyikan');
    } catch (e) {
      expect(toAppException(e).code, 'forbidden');
    }
    await adminClient!.rpc('hide_review', params: {'p_review': mine.single.id, 'p_reason': 'Uji integrasi $stamp'});
    expect(await guest.reviews(clinicId), isEmpty);
    final after = await guestClient!.from('clinics').select('rating_avg, rating_count').eq('id', clinicId).single();
    expect((after['rating_avg'] as num).toDouble(), 0.0);
    expect(after['rating_count'], 0);
    expect((await patient.myReviews()).single.hidden, isTrue);
  });
}
