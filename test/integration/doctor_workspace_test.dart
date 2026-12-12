@Tags(['integration'])
library;

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/errors.dart';
import 'package:klinikku/data/doctor_repository.dart';
import 'package:klinikku/data/patient_repository.dart';
import 'package:klinikku/models/doctor_work.dart';
import 'package:klinikku/models/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FactorType, SupabaseClient;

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
  // Password acak per eksekusi, hanya untuk akun uji yang dihapus di akhir.
  final password = List.generate(24, (_) => 'abcdefghijkmnpqrstuvwxyz23456789'[rnd.nextInt(32)]).join();
  final ownerEmail = 'drown$stamp@contoh.test';
  final doctorEmail = 'drdok$stamp@contoh.test';
  final patientEmail = 'drpas$stamp@contoh.test';
  final clinicName = 'Klinik Uji Dokter $stamp';
  late String doctorId, apptId;
  SupabaseClient? clinicClient, doctorClient, patientClient;

  /// Dapat dijalankan berulang dan tahan setUp yang gagal di tengah: semuanya dikunci pada `stamp`.
  /// Rekam medis tidak bisa dihapus lewat jalur biasa (trigger), jadi pembersihan memakai peran replika
  /// (hanya oleh postgres di database uji lokal).
  Future<void> cleanup() async {
    await clinicClient?.dispose();
    await doctorClient?.dispose();
    await patientClient?.dispose();
    await _psql('''
set session_replication_role = replica;
delete from public.record_addenda where record_id in (select r.id from public.medical_records r join public.appointments a on a.id = r.appointment_id join public.clinics c on c.id = a.clinic_id where c.name = '$clinicName');
delete from public.medical_records where appointment_id in (select a.id from public.appointments a join public.clinics c on c.id = a.clinic_id where c.name = '$clinicName');
delete from public.appointment_notes where appointment_id in (select a.id from public.appointments a join public.clinics c on c.id = a.clinic_id where c.name = '$clinicName');
delete from public.appointments where clinic_id in (select id from public.clinics where name = '$clinicName');
delete from public.queue_states where doctor_id in (select d.id from public.doctors d join public.clinics c on c.id = d.clinic_id where c.name = '$clinicName');
delete from public.health_profiles where user_id in (select id from auth.users where email = '$patientEmail');
delete from public.doctor_licenses where doctor_id in (select d.id from public.doctors d join public.clinics c on c.id = d.clinic_id where c.name = '$clinicName');
delete from public.doctors where clinic_id in (select id from public.clinics where name = '$clinicName');
delete from public.clinic_licenses where clinic_id in (select id from public.clinics where name = '$clinicName');
delete from public.clinics where name = '$clinicName';
delete from public.profiles where id in (select id from auth.users where email in ('$ownerEmail', '$doctorEmail', '$patientEmail'));
delete from auth.users where email in ('$ownerEmail', '$doctorEmail', '$patientEmail');
''');
  }

  Future<SupabaseClient> strongClient(String email) async {
    // Sesi kuat: password + authenticator (TOTP didaftarkan lewat API, seperti aplikasi).
    final c = newClient();
    await c.auth.signInWithPassword(email: email, password: password);
    final enroll = await c.auth.mfa.enroll(factorType: FactorType.totp, issuer: 'KlinikKu');
    await c.auth.mfa.challengeAndVerify(factorId: enroll.id, code: totp(enroll.totp!.secret));
    return c;
  }

  setUpAll(() async {
    try {
      final out = await _psql('''
do \$\$
declare
  v_owner uuid := gen_random_uuid(); v_doc_user uuid := gen_random_uuid(); v_pat uuid := gen_random_uuid();
  v_clinic uuid; v_doc uuid; v_appt uuid := gen_random_uuid(); v_i int; v_uid uuid; v_email text;
  v_today date := (now() at time zone 'Asia/Jakarta')::date;
begin
  for v_i in 1..3 loop
    v_uid := case v_i when 1 then v_owner when 2 then v_doc_user else v_pat end;
    v_email := case v_i when 1 then '$ownerEmail' when 2 then '$doctorEmail' else '$patientEmail' end;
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
  update public.profiles set role = 'doctor' where id = v_doc_user;
  update public.profiles set full_name = 'Uji Pasien Dokter', phone = '081200000077', consent_at = now() where id = v_pat;
  insert into public.clinics (owner_id, name, kind, address, district, phone, status, license_expires_on)
  values (v_owner, '$clinicName', 'pratama', 'Jl. Contoh Uji Dokter', 'Medan Kota', '0610000096', 'approved', '2099-12-31')
  returning id into v_clinic;
  insert into public.clinic_licenses (clinic_id) values (v_clinic);
  insert into public.doctors (clinic_id, user_id, name, specialty_id, slot_minutes, status, verified_at)
  values (v_clinic, v_doc_user, 'dr. Uji Ruang Kerja', (select min(id) from public.specialties), 30, 'approved', now())
  returning id into v_doc;
  insert into public.doctor_licenses (doctor_id) values (v_doc);
  insert into public.appointments (id, clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
    status, queue_no, queue_date, queue_pos)
  values (v_appt, v_clinic, v_doc, v_pat, 'Uji Pasien Dokter', '081200000077', now(), now() + interval '30 minutes',
    'checked_in', 1, v_today, 1);
  insert into public.appointment_notes (appointment_id, complaint) values (v_appt, 'KELUHAN UJI RAHASIA');
  insert into public.health_profiles (user_id, birth_date, gender, allergies)
  values (v_pat, '1990-05-17', 'P', 'Penisilin uji');
end \$\$;
select d.id || ' ' || a.id from public.doctors d join public.clinics c on c.id = d.clinic_id
  join public.appointments a on a.doctor_id = d.id where c.name = '$clinicName';
''');
      final parts = out.split(' ');
      doctorId = parts[0];
      apptId = parts[1];
      clinicClient = await strongClient(ownerEmail);
      doctorClient = await strongClient(doctorEmail);
      patientClient = newClient();
      await patientClient!.auth.signInWithPassword(email: patientEmail, password: password);
    } catch (_) {
      await cleanup(); // setUp gagal di tengah: bersihkan dulu, lalu teruskan galatnya
      rethrow;
    }
  });

  tearDownAll(cleanup);

  test(
    'panggil berikutnya -> kirim rekam medis -> pasien membaca; klinik nol baris; kirim kedua already_completed',
    () async {
      final doctor = SupabaseDoctorRepository(doctorClient!);
      final now = DateTime.now().toUtc();

      final me = await doctor.me();
      expect(me.id, doctorId);
      expect(me.isActive, isTrue);

      // Jadwal dan cuti dibaca lewat kolom yang diberi hak (kosong pada fixture ini).
      final schedule = await doctor.schedule(doctorId, now);
      expect(schedule.sessions, isEmpty);
      expect(schedule.timeOff, isEmpty);

      final queue = await doctor.todayQueue(now);
      expect(queue.waiting.map((e) => e.id), [apptId]);
      expect(queue.current, isNull);

      // Panggil berikutnya: janji menjadi in_progress; jendela data pasien terbuka untuk dokter.
      expect(await doctor.callNext(), apptId);
      expect((await doctor.todayQueue(now)).current?.id, apptId);
      final view = await doctor.patient(apptId, now);
      expect(view.windowOpen, isTrue);
      expect(view.complaint, 'KELUHAN UJI RAHASIA');
      expect(view.health?.allergies, 'Penisilin uji');

      // Tidak ada yang menunggu: server mengembalikan NULL (bukan galat) ketika antrean kosong.
      // (Pasien masih diperiksa, jadi dipanggil lagi = still_in_progress.)
      expect((await _expectFails(doctor.callNext())).code, 'still_in_progress');

      // Diagnosis wajib: ditolak server sebelum apa pun disimpan.
      expect(
        (await _expectFails(doctor.submitRecord(apptId, const RecordDraft(subjective: 'x')))).code,
        'assessment_required',
      );

      final recId = await doctor.submitRecord(
        apptId,
        const RecordDraft(
          subjective: 'Batuk tiga hari',
          assessment: 'ISPA uji',
          plan: 'Istirahat',
          patientNote: 'Kontrol bila demam',
          prescriptions: [PrescriptionLine(name: 'Parasetamol', dose: '3 x 1', instructions: 'Sesudah makan')],
        ),
      );

      // Pasien membaca rekam medisnya sendiri.
      final mine = await SupabasePatientRepository(patientClient!).record(recId);
      expect(mine.assessment, 'ISPA uji');
      expect(mine.prescriptions.single.name, 'Parasetamol');
      expect(mine.patientNote, 'Kontrol bila demam');

      // Klinik tidak membaca isi rekam medis maupun keluhan: nol baris.
      expect(await clinicClient!.from('medical_records').select('id'), isEmpty);
      expect(await clinicClient!.from('appointment_notes').select('appointment_id'), isEmpty);
      expect(await _psql("select count(*) from public.appointment_notes where complaint = 'KELUHAN UJI RAHASIA'"), '1');

      // Kirim kedua untuk janji yang sama: already_completed, dan tidak ada rekam medis kedua.
      final again = await _expectFails(doctor.submitRecord(apptId, const RecordDraft(assessment: 'Diagnosis lain')));
      expect(again.code, 'already_completed');
      expect(await _psql("select count(*) from public.medical_records where appointment_id = '$apptId'"), '1');

      // Dokter menemukan rekam medisnya di arsip, menambah catatan, dan pasien ikut melihatnya.
      final archive = await doctor.myRecords(query: 'uji pasien');
      expect(archive.map((r) => r.id), [recId]);
      expect(await doctor.myRecords(query: 'tidak ada nama ini'), isEmpty);
      await doctor.addAddendum(recId, 'Hasil susulan normal');
      expect((await doctor.record(recId)).addenda.single.body, 'Hasil susulan normal');
      expect(
        (await SupabasePatientRepository(patientClient!).record(recId)).addenda.single.body,
        'Hasil susulan normal',
      );
      expect((await _expectFails(doctor.addAddendum(recId, '   '))).code, 'invalid_payload');

      // Antrean kosong lagi: NULL dari server tidak dianggap galat.
      expect(await doctor.callNext(), isNull);
      expect((await doctor.todayQueue(now)).done.map((e) => e.id), [apptId]);

      // Tidak ada tombol ubah: UPDATE langsung pada rekam medis ditolak.
      await expectLater(
        doctorClient!.from('medical_records').update({'assessment': 'diubah'}).eq('id', recId),
        throwsA(anything),
      );
      expect((await doctor.record(recId)).assessment, 'ISPA uji');
    },
  );
}
