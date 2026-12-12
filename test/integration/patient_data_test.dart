@Tags(['integration'])
library;

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/data/patient_repository.dart';
import 'package:klinikku/models/appointment.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import 'helpers.dart';

/// SQL sebagai postgres di kontainer database lokal (tanpa kunci service_role), hanya untuk menyiapkan fixture.
Future<String> _psql(String sql) async {
  final r = await Process.run('docker', [
    'exec', 'supabase_db_klinikku', 'psql', '-U', 'postgres', '-q', '-A', '-t', '-v', 'ON_ERROR_STOP=1', '-c', sql,
  ]);
  expect(r.exitCode, 0, reason: '${r.stderr}');
  return (r.stdout as String).trim();
}

void main() {
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final rnd = Random.secure();
  final password = List.generate(24, (_) => 'abcdefghijkmnpqrstuvwxyz23456789'[rnd.nextInt(32)]).join();
  final emailA = 'pasA$stamp@contoh.test', emailB = 'pasB$stamp@contoh.test';
  late String doctorId, apptA, apptB;
  late SupabaseClient a;
  late SupabaseClient b;

  setUpAll(() async {
    final out = await _psql('''
do \$\$
declare
  v_a uuid := gen_random_uuid(); v_b uuid := gen_random_uuid(); v_owner uuid := gen_random_uuid();
  v_clinic uuid; v_doc uuid; v_today date := (now() at time zone 'Asia/Jakarta')::date; v_i int;
  v_uid uuid; v_email text;
begin
  for v_i in 1..2 loop
    v_uid := case v_i when 1 then v_a else v_b end;
    v_email := case v_i when 1 then '$emailA' else '$emailB' end;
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
    update public.profiles set full_name = 'Uji Pasien ' || v_i, phone = '0812000000' || v_i, consent_at = now() where id = v_uid;
  end loop;
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at, confirmation_token, recovery_token,
    email_change, email_change_token_new, email_change_token_current, phone_change, phone_change_token,
    reauthentication_token)
  values (v_owner, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    'pasowner$stamp@contoh.test', '', now(), '{"provider":"email","providers":["email"]}', '{}', now(), now(),
    '', '', '', '', '', '', '', '');
  insert into public.clinics (owner_id, name, kind, address, district, phone, status, license_expires_on)
  values (v_owner, 'Klinik Uji Pasien $stamp', 'pratama', 'Jl. Contoh Uji Pasien', 'Medan Kota', '0610000098',
    'approved', '2099-12-31') returning id into v_clinic;
  insert into public.clinic_licenses (clinic_id) values (v_clinic);
  insert into public.doctors (clinic_id, name, specialty_id, slot_minutes, status, verified_at)
  values (v_clinic, 'dr. Uji Pasien', (select min(id) from public.specialties), 30, 'approved', now())
  returning id into v_doc;
  insert into public.appointments (id, clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
    status, queue_no, queue_date, queue_pos)
  values (gen_random_uuid(), v_clinic, v_doc, v_a, 'Uji Pasien 1', '08120000001', now(), now() + interval '30 minutes',
    'checked_in', 1, v_today, 1),
    (gen_random_uuid(), v_clinic, v_doc, v_b, 'Uji Pasien 2', '08120000002', now() + interval '1 hour',
    now() + interval '90 minutes', 'checked_in', 2, v_today, 2);
end \$\$;
select d.id || ' ' || (select id from public.appointments where patient_id = (select id from auth.users where email = '$emailA'))
  || ' ' || (select id from public.appointments where patient_id = (select id from auth.users where email = '$emailB'))
from public.doctors d join public.clinics c on c.id = d.clinic_id where c.name = 'Klinik Uji Pasien $stamp';
''');
    final parts = out.split(' ');
    doctorId = parts[0];
    apptA = parts[1];
    apptB = parts[2];
    a = newClient();
    b = newClient();
    await a.auth.signInWithPassword(email: emailA, password: password);
    await b.auth.signInWithPassword(email: emailB, password: password);
  });

  tearDownAll(() async {
    await a.dispose();
    await b.dispose();
    await _psql('''
delete from public.health_profiles where user_id in (select id from auth.users where email in ('$emailA', '$emailB'));
delete from public.appointments where clinic_id in (select id from public.clinics where name = 'Klinik Uji Pasien $stamp');
delete from public.queue_states where doctor_id = '$doctorId';
delete from public.clinics where name = 'Klinik Uji Pasien $stamp';
delete from auth.users where email in ('$emailA', '$emailB', 'pasowner$stamp@contoh.test');
''');
  });

  test('profil kesehatan: simpan dua kali (insert lalu update) sebagai user biasa berhasil', () async {
    final repo = SupabasePatientRepository(a);
    expect((await repo.healthProfile()).gender, isNull);
    await repo.saveHealthProfile(HealthProfile(birthDate: DateTime.utc(1990, 5, 17), gender: 'P', allergies: ' Penisilin '));
    var p = await repo.healthProfile();
    expect((p.birthDate, p.gender, p.allergies), (DateTime.utc(1990, 5, 17), 'P', 'Penisilin'));
    await repo.saveHealthProfile(const HealthProfile(gender: 'L', allergies: ''));
    p = await repo.healthProfile();
    expect((p.birthDate, p.gender, p.allergies), (null, 'L', null));
    expect(await _psql("select count(*) from public.health_profiles where user_id = (select id from auth.users where email = '$emailA')"), '1');
  });

  test('pasien membaca queue_states miliknya (hanya angka) dan tidak membaca janji orang lain', () async {
    final q = await a.from('queue_states').select().eq('doctor_id', doctorId);
    expect(q, hasLength(1));
    expect(q.first.keys.toSet(), {'doctor_id', 'queue_date', 'current_no', 'waiting_nos'});
    expect(q.first['waiting_nos'], [1, 2]);

    final mine = await a.from('appointments').select('id, patient_id');
    expect(mine, hasLength(1));
    expect(mine.first['id'], apptA);
    expect(await a.from('appointments').select('id').eq('id', apptB), isEmpty);
    expect(await b.from('appointments').select('id').eq('id', apptA), isEmpty);

    // Antrean lewat repositori: nomor saya 1, orang di depan 0; B nomor 2, 1 orang di depan.
    final repoB = SupabasePatientRepository(b);
    final apptModel = await repoB.appointment(apptB);
    expect(apptModel.status, 'checked_in');
    expect(apptModel.queueNo, 2);
  });
}
