@Tags(['integration'])
library;

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/errors.dart';
import 'package:klinikku/data/patient_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException, SupabaseClient;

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
  final ownerEmail = 'hpown$stamp@contoh.test';
  final patientEmail = 'hppas$stamp@contoh.test';
  final clinicName = 'Klinik Uji Hapus Akun $stamp';
  const byClinic = "from public.appointments a join public.clinics c on c.id = a.clinic_id where c.name = ";
  late String apptDone, apptUpcoming;
  String? startedAt; // batas bawah untuk baris audit yang dibuat tes ini
  SupabaseClient? patientClient, freshClient, guestClient;

  /// Tahan setUp yang gagal di tengah: semuanya dikunci pada `stamp`. Trigger dimatikan (replica) agar rekam medis dan
  /// tagihan uji bisa dihapus; karena FK ikut mati, anak dihapus eksplisit lebih dulu.
  Future<void> cleanup() async {
    await patientClient?.dispose();
    await freshClient?.dispose();
    await guestClient?.dispose();
    await _psql('''
set session_replication_role = replica;
delete from public.record_addenda where record_id in (select m.id from public.medical_records m where m.appointment_id in (select a.id $byClinic'$clinicName'));
delete from public.medical_records where appointment_id in (select a.id $byClinic'$clinicName');
delete from public.invoices where clinic_id in (select id from public.clinics where name = '$clinicName');
delete from public.notifications where appointment_id in (select a.id $byClinic'$clinicName');
delete from public.reviews where clinic_id in (select id from public.clinics where name = '$clinicName');
delete from public.appointment_notes where appointment_id in (select a.id $byClinic'$clinicName');
delete from public.appointments where clinic_id in (select id from public.clinics where name = '$clinicName');
delete from public.queue_states where doctor_id in (select d.id from public.doctors d join public.clinics c on c.id = d.clinic_id where c.name = '$clinicName');
delete from public.doctor_licenses where doctor_id in (select d.id from public.doctors d join public.clinics c on c.id = d.clinic_id where c.name = '$clinicName');
delete from public.doctors where clinic_id in (select id from public.clinics where name = '$clinicName');
delete from public.clinic_licenses where clinic_id in (select id from public.clinics where name = '$clinicName');
delete from public.clinics where name = '$clinicName';
${startedAt == null ? '' : "delete from public.audit_logs where action = 'account_deleted' and created_at >= '$startedAt';"}
delete from public.profiles where id in (select id from auth.users where email in ('$ownerEmail', '$patientEmail'));
delete from auth.identities where user_id in (select id from auth.users where email in ('$ownerEmail', '$patientEmail'));
delete from auth.users where email in ('$ownerEmail', '$patientEmail');
''');
  }

  String userInsert(String id, String email) =>
      '''
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at, confirmation_token, recovery_token,
  email_change, email_change_token_new, email_change_token_current, phone_change, phone_change_token,
  reauthentication_token)
values ('$id', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$email',
  extensions.crypt('$password', extensions.gen_salt('bf')), now(), '{"provider":"email","providers":["email"]}',
  '{}', now(), now(), '', '', '', '', '', '', '', '');
insert into auth.identities (provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
values ('$id', '$id', jsonb_build_object('sub', '$id', 'email', '$email', 'email_verified', true),
  'email', now(), now(), now());''';

  setUpAll(() async {
    try {
      startedAt = await _psql("select to_char(clock_timestamp() at time zone 'utc', 'YYYY-MM-DD\"T\"HH24:MI:SS.US\"Z\"')");
      final ids = (await _psql("select gen_random_uuid() || ' ' || gen_random_uuid()")).split(' ');
      final owner = ids[0], pat = ids[1];
      final out = await _psql('''
${userInsert(owner, ownerEmail)}
${userInsert(pat, patientEmail)}
update public.profiles set role = 'clinic' where id = '$owner';
update public.profiles set full_name = 'Rahma Hapus Uji', phone = '081200000077', consent_at = now() where id = '$pat';
insert into public.clinics (owner_id, name, kind, address, district, phone, status, license_expires_on)
values ('$owner', '$clinicName', 'pratama', 'Jl. Contoh Uji Hapus', 'Medan Kota', '0610000096', 'approved', '2099-12-31');
insert into public.clinic_licenses (clinic_id) select id from public.clinics where name = '$clinicName';
insert into public.doctors (clinic_id, name, specialty_id, slot_minutes, status, verified_at)
select id, 'dr. Uji Hapus', (select min(id) from public.specialties), 30, 'approved', now() from public.clinics where name = '$clinicName';
insert into public.doctor_licenses (doctor_id) select d.id from public.doctors d join public.clinics c on c.id = d.clinic_id where c.name = '$clinicName';
insert into public.appointments (clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
  status, completed_at)
select c.id, d.id, '$pat', 'Rahma Hapus Uji', '081200000077', now() - interval '1 hour', now() - interval '30 minutes',
  'completed', now() - interval '20 minutes'
from public.clinics c join public.doctors d on d.clinic_id = c.id where c.name = '$clinicName';
insert into public.appointments (clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at, status)
select c.id, d.id, '$pat', 'Rahma Hapus Uji', '081200000077', now() + interval '3 days', now() + interval '3 days 30 minutes',
  'confirmed'
from public.clinics c join public.doctors d on d.clinic_id = c.id where c.name = '$clinicName';
insert into public.medical_records (appointment_id, author_id, patient_id, patient_name, doctor_name, clinic_name, assessment)
select a.id, '$owner', '$pat', 'Rahma Hapus Uji', 'dr. Uji Hapus', '$clinicName', 'Faringitis'
$byClinic'$clinicName' and a.status = 'completed';
select (select a.id $byClinic'$clinicName' and a.status = 'completed')
  || ' ' || (select a.id $byClinic'$clinicName' and a.status = 'confirmed');
''');
      final parts = out.split('\n').last.split(' ');
      apptDone = parts[0];
      apptUpcoming = parts[1];
      patientClient = newClient();
      await patientClient!.auth.signInWithPassword(email: patientEmail, password: password);
      guestClient = newClient();
    } catch (_) {
      await cleanup(); // setUp gagal di tengah: bersihkan dulu, lalu teruskan galatnya
      rethrow;
    }
  });

  tearDownAll(cleanup);

  test('hapus akun lewat PostgREST: data hilang, tidak bisa masuk lagi, daftar ulang dengan email sama tidak melihat apa pun', () async {
    final patient = SupabasePatientRepository(patientClient!);
    await patient.addReview(apptDone, 5, 'Bagus sekali');
    expect(await patient.myAppointments(), hasLength(2));
    expect(await _psql("select rating_count from public.clinics where name = '$clinicName'"), '1');

    await patient.deleteMyAccount();

    // Server: akun login dan profil hilang, janji mendatang batal, ulasan hilang, rating dihitung ulang.
    expect(await _psql("select count(*) from auth.users where email = '$patientEmail'"), '0');
    expect(await _psql('select count(*) from public.profiles where id not in (select id from auth.users)'), '0');
    expect(await _psql("select status || ':' || cancel_reason from public.appointments where id = '$apptUpcoming'"), 'cancelled:Akun pasien dihapus');
    expect(
      await _psql("select patient_name || ':' || coalesce(patient_phone, 'null') || ':' || coalesce(patient_id::text, 'null') from public.appointments where id = '$apptDone'"),
      'Akun dihapus:null:null',
    );
    expect(await _psql("select rating_count || ':' || rating_avg from public.clinics where name = '$clinicName'"), '0:0.00');
    // Rekam medis tetap, dengan nama saat kunjungan, tanpa tautan akun.
    expect(
      await _psql("select m.patient_name || ':' || coalesce(m.patient_id::text, 'null') from public.medical_records m where m.appointment_id = '$apptDone'"),
      'Rahma Hapus Uji:null',
    );

    // Token lama: nol baris dan galat terkendali (bukan galat mentah).
    expect(await patient.myAppointments(), isEmpty);
    try {
      await patient.deleteMyAccount();
      fail('Seharusnya ditolak');
    } catch (e) {
      expect(toAppException(e).code, 'forbidden');
    }

    // Masuk dengan akun lama tidak mungkin.
    await expectLater(guestClient!.auth.signInWithPassword(email: patientEmail, password: password), throwsA(isA<AuthException>()));

    // Daftar ulang dengan email yang sama = akun baru tanpa data lama.
    final id = await _psql('select gen_random_uuid()');
    await _psql('''
${userInsert(id, patientEmail)}
update public.profiles set full_name = 'Pasien Baru', phone = '081200000078', consent_at = now() where id = '$id';
''');
    freshClient = newClient();
    await freshClient!.auth.signInWithPassword(email: patientEmail, password: password);
    final fresh = SupabasePatientRepository(freshClient!);
    expect(await fresh.myAppointments(), isEmpty);
    expect(await fresh.myRecords(), isEmpty);
    expect(await fresh.myReviews(), isEmpty);
    expect(await fresh.notifications(), isEmpty);
  });
}
