@Tags(['integration'])
library;

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/errors.dart';
import 'package:klinikku/core/wib.dart';
import 'package:klinikku/data/clinic_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FactorType, SupabaseClient;

import 'helpers.dart';

/// SQL sebagai postgres di kontainer database lokal (tanpa kunci service_role), hanya untuk fixture dan pemeriksaan.
Future<String> _psql(String sql) async {
  final r = await Process.run('docker', [
    'exec', 'supabase_db_klinikku', 'psql', '-U', 'postgres', '-q', '-A', '-t', '-v', 'ON_ERROR_STOP=1', '-c', sql,
  ]);
  expect(r.exitCode, 0, reason: '${r.stderr}');
  return (r.stdout as String).trim();
}

Future<AppException> _expectFails(Future<Object?> call) async {
  try {
    await call;
  } catch (e) {
    return toAppException(e);
  }
  fail('Seharusnya gagal');
}

void main() {
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final rnd = Random.secure();
  // Password dan kode acak per eksekusi, hanya untuk akun uji yang dihapus di akhir.
  String random(int n, String alphabet) => List.generate(n, (_) => alphabet[rnd.nextInt(alphabet.length)]).join();
  final password = random(24, 'abcdefghijkmnpqrstuvwxyz23456789');
  final ownerEmail = 'opsown$stamp@contoh.test', patientEmail = 'opspas$stamp@contoh.test';
  final clinicName = 'Klinik Uji Operasional $stamp';
  final bookingCode = random(8, 'ABCDEFGHJKMNPQRSTUVWXYZ23456789');
  late String clinicId, doctorId, apptId;
  SupabaseClient? clinicClient, patientClient;
  late SupabaseClinicRepository repo;

  /// Dapat dijalankan berulang dan tahan setUp yang gagal di tengah: semuanya dikunci pada `stamp`.
  Future<void> cleanup() async {
    await clinicClient?.dispose();
    await patientClient?.dispose();
    await _psql('''
delete from public.appointment_notes where appointment_id in (select a.id from public.appointments a join public.clinics c on c.id = a.clinic_id where c.name = '$clinicName');
delete from public.appointments where clinic_id in (select id from public.clinics where name = '$clinicName');
delete from public.queue_states where doctor_id in (select d.id from public.doctors d join public.clinics c on c.id = d.clinic_id where c.name = '$clinicName');
delete from public.clinics where name = '$clinicName';
delete from auth.users where email in ('$ownerEmail', '$patientEmail');
''');
  }

  setUpAll(() async {
    try {
      final out = await _psql('''
do \$\$
declare
  v_owner uuid := gen_random_uuid(); v_pat uuid := gen_random_uuid(); v_clinic uuid; v_doc uuid; v_i int;
  v_uid uuid; v_email text;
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
  update public.profiles set full_name = 'Uji Pasien Ops', phone = '081200000042', consent_at = now() where id = v_pat;
  insert into public.clinics (owner_id, name, kind, address, district, phone, status, license_expires_on)
  values (v_owner, '$clinicName', 'pratama', 'Jl. Contoh Uji Operasional', 'Medan Kota', '0610000097', 'approved', '2099-12-31')
  returning id into v_clinic;
  insert into public.clinic_licenses (clinic_id) values (v_clinic);
  insert into public.doctors (clinic_id, name, specialty_id, slot_minutes, status, verified_at)
  values (v_clinic, 'dr. Uji Operasional', (select min(id) from public.specialties), 30, 'approved', now())
  returning id into v_doc;
  insert into public.appointments (clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
    status, booking_code)
  values (v_clinic, v_doc, v_pat, 'Uji Pasien Ops', '081200000042', now(), now() + interval '30 minutes',
    'confirmed', '$bookingCode');
  insert into public.appointment_notes (appointment_id, complaint)
  select id, 'KELUHAN RAHASIA UJI' from public.appointments where booking_code = '$bookingCode';
end \$\$;
select c.id || ' ' || d.id || ' ' || a.id
from public.clinics c join public.doctors d on d.clinic_id = c.id join public.appointments a on a.clinic_id = c.id
where c.name = '$clinicName';
''');
      final parts = out.split(' ');
      clinicId = parts[0];
      doctorId = parts[1];
      apptId = parts[2];

      // Klinik harus sesi kuat: password + authenticator (TOTP didaftarkan lewat API, seperti aplikasi).
      clinicClient = newClient();
      await clinicClient!.auth.signInWithPassword(email: ownerEmail, password: password);
      final enroll = await clinicClient!.auth.mfa.enroll(factorType: FactorType.totp, issuer: 'KlinikKu');
      await clinicClient!.auth.mfa.challengeAndVerify(factorId: enroll.id, code: totp(enroll.totp!.secret));
      patientClient = newClient();
      await patientClient!.auth.signInWithPassword(email: patientEmail, password: password);
      repo = SupabaseClinicRepository(clinicClient!);
    } catch (_) {
      await cleanup(); // setUp gagal di tengah: bersihkan dulu, lalu teruskan galatnya
      rethrow;
    }
  });

  tearDownAll(cleanup);

  Future<Map<String, int?>> todayQueue() async {
    final list = await repo.appointmentsOn(clinicId, wibDay(DateTime.now()));
    return {for (final a in list) a.id: a.queueNo};
  }

  test('check-in: kode huruf kecil dan berspasi diterima server; kode salah dan ulang ditolak', () async {
    final wrong = await _expectFails(repo.checkIn('zzzzzzzz'));
    expect(wrong.code, 'not_found');

    final id = await repo.checkIn('  ${bookingCode.substring(0, 4).toLowerCase()} ${bookingCode.substring(4).toLowerCase()} ');
    expect(id, apptId);
    expect((await todayQueue())[apptId], 1);

    final again = await _expectFails(repo.checkIn(bookingCode));
    expect(again.code, 'invalid_transition');
  });

  test('klinik membaca janji tetapi tidak pernah keluhan', () async {
    final rows = await clinicClient!.from('appointment_notes').select('appointment_id, complaint');
    expect(rows, isEmpty);
    expect(await _psql("select count(*) from public.appointment_notes where complaint = 'KELUHAN RAHASIA UJI'"), '1');
    final list = await repo.appointmentsOn(clinicId, wibDay(DateTime.now()));
    expect(list.map((a) => a.id), contains(apptId));
    expect(list.firstWhere((a) => a.id == apptId).doctorName, 'dr. Uji Operasional');
  });

  test('pasien langsung: tanpa kode berhasil; kode pasien salah (NULL dari server) tidak pernah dianggap berhasil', () async {
    final before = (await todayQueue()).length;
    final id = await repo.addWalkIn(doctorId: doctorId, name: 'Pasien Datang', phone: '0812 0000 7777');
    expect(id, isNotEmpty);
    expect((await todayQueue()).length, before + 1);

    // Server mengembalikan NULL untuk kode salah; repositori memetakannya ke galat, bukan sukses.
    final raw = await clinicClient!.rpc('add_walk_in', params: {
      'p_doctor': doctorId,
      'p_name': 'Pasien Salah Kode',
      'p_phone': '081200008888',
      'p_patient_code': 'SALAHKODE',
    });
    expect(raw, isNull, reason: 'kontrak server: NULL, bukan galat');

    final err = await _expectFails(
      repo.addWalkIn(doctorId: doctorId, name: 'Pasien Salah Kode', phone: '081200008888', patientCode: ' salah kode '),
    );
    expect(err.code, 'patient_code_invalid');
    expect((await todayQueue()).length, before + 1, reason: 'tidak ada janji baru dari kode salah');
  });

  test('pasien langsung dengan kode pasien benar menautkan akun; kode sekali pakai', () async {
    final code = await patientClient!.rpc('create_patient_code') as String;
    final id = await repo.addWalkIn(
      doctorId: doctorId,
      name: 'Uji Pasien Ops',
      phone: '081200000042',
      patientCode: ' ${code.toLowerCase()} ',
    );
    expect(
      await _psql("select (patient_id = (select id from auth.users where email = '$patientEmail'))::text from public.appointments where id = '$id'"),
      'true',
    );
    final reuse = await _expectFails(
      repo.addWalkIn(doctorId: doctorId, name: 'Uji Pasien Ops', phone: '081200000042', patientCode: code),
    );
    expect(reuse.code, 'patient_code_invalid');
  });

  test('layanan: tambah, kembar, nama berspasi ribuan, dan harga di luar batas dipetakan ke pesan Indonesia', () async {
    await repo.saveService(clinicId: clinicId, name: 'Cek gula darah', price: 25000, active: true);
    final list = await repo.services(clinicId);
    expect(list.single.price, 25000);

    final dup = await _expectFails(repo.saveService(clinicId: clinicId, name: 'cek GULA darah', price: 1, active: true));
    expect(dup.code, 'service_duplicate');
    final spaces = await _expectFails(
      repo.saveService(clinicId: clinicId, name: '${' ' * 5000}ab', price: 1, active: true),
    );
    expect(spaces.code, 'invalid_service');
    final tooBig = await _expectFails(repo.saveService(clinicId: clinicId, name: 'Mahal', price: 100000001, active: true));
    expect(tooBig.code, 'invalid_service');

    await repo.saveService(id: list.single.id, clinicId: clinicId, name: 'Cek gula darah', price: 30000, active: false);
    final after = (await repo.services(clinicId)).single;
    expect((after.price, after.active), (30000, false));
  });

  test('cuti: daftar yang akan datang dan janji bentrok dibaca dengan kolom yang benar', () async {
    final today = wibDay(DateTime.now());
    final from = today.add(const Duration(days: 5)), to = today.add(const Duration(days: 6));
    expect(await repo.timeOffConflicts(doctorId, from, to), isEmpty);
    await repo.addTimeOff(doctorId: doctorId, from: from, to: to, note: 'Uji', cancelConflicts: false);
    final list = await repo.timeOffList(clinicId, today: today);
    expect(list.single.doctorName, 'dr. Uji Operasional');
    expect((list.single.from, list.single.to, list.single.note), (from, to, 'Uji'));
    expect(await repo.hasUpcomingAppointments(doctorId), isA<bool>());
  });
}
