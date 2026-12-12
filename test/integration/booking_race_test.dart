@Tags(['integration'])
library;

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException, SupabaseClient;

import 'helpers.dart';

/// Menjalankan SQL sebagai postgres di kontainer database lokal (sama seperti `setRole`; tanpa kunci service_role).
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

/// Hasil satu panggilan `book`: 'ok' atau kode galat P0001.
Future<String> _attempt(Future<dynamic> call) async {
  try {
    await call;
    return 'ok';
  } on PostgrestException catch (e) {
    return e.code == 'P0001' ? e.message : 'db:${e.code}';
  }
}

/// 09.00 WIB pada hari ke-[days] dari hari ini (WIB), dalam UTC.
String _slot(int days) {
  final wib = DateTime.now().toUtc().add(const Duration(hours: 7));
  return DateTime.utc(wib.year, wib.month, wib.day + days, 2).toIso8601String();
}

void main() {
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final rnd = Random.secure();
  // Password acak per eksekusi, hanya untuk akun uji yang dihapus di akhir.
  final password = List.generate(24, (_) => 'abcdefghijkmnpqrstuvwxyz23456789'[rnd.nextInt(32)]).join();
  final clients = <SupabaseClient>[];
  late List<String> doctors;

  setUpAll(() async {
    // 11 pasien (profil lengkap, password) dan 5 klinik approved, masing-masing satu dokter 30 menit, praktik setiap hari.
    final ids = await _psql('''
do \$\$
declare
  v_uid uuid;
  v_clinic uuid;
  v_doc uuid;
  v_email text;
begin
  for i in 0..10 loop
    v_uid := gen_random_uuid();
    v_email := format('race$stamp-%s@contoh.test', i);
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
    update public.profiles set full_name = 'Uji Balapan ' || i, phone = '0812' || lpad(i::text, 8, '0'),
      consent_at = now() where id = v_uid;
  end loop;
  for i in 1..5 loop
    v_uid := gen_random_uuid();
    insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at, confirmation_token, recovery_token,
      email_change, email_change_token_new, email_change_token_current, phone_change, phone_change_token,
      reauthentication_token)
    values (v_uid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
      format('raceowner$stamp-%s@contoh.test', i), '', now(), '{"provider":"email","providers":["email"]}', '{}',
      now(), now(), '', '', '', '', '', '', '', '');
    insert into public.clinics (owner_id, name, kind, address, district, phone, status, license_expires_on)
    values (v_uid, format('Klinik Uji Balapan $stamp-%s', i), 'pratama', 'Jl. Contoh Uji Balapan', 'Medan Kota',
      '0610000099', 'approved', '2099-12-31')
    returning id into v_clinic;
    insert into public.clinic_licenses (clinic_id) values (v_clinic);
    insert into public.doctors (clinic_id, name, specialty_id, slot_minutes, status, verified_at)
    values (v_clinic, format('dr. Uji Balapan %s', i), (select min(id) from public.specialties), 30, 'approved', now())
    returning id into v_doc;
    insert into public.doctor_licenses (doctor_id, email, sip, sip_expires_on)
    values (v_doc, format('racedoc$stamp-%s@contoh.test', i), 'UJI/SIP/BALAPAN', '2099-12-31');
    insert into public.doctor_sessions (doctor_id, weekday, start_time, end_time)
    select v_doc, w, '08:00', '17:00' from generate_series(1, 7) w;
  end loop;
end \$\$;
select d.id from public.doctors d join public.clinics c on c.id = d.clinic_id
where c.name like 'Klinik Uji Balapan $stamp-%' order by c.name;
''');
    doctors = ids.split(RegExp(r'\s+'));
    expect(doctors, hasLength(5));

    for (var i = 0; i <= 10; i++) {
      final c = newClient();
      clients.add(c);
      await c.auth.signInWithPassword(email: 'race$stamp-$i@contoh.test', password: password);
    }
  });

  tearDownAll(() async {
    for (final c in clients) {
      await c.dispose();
    }
    // Riwayat janji memakai on delete restrict: hapus catatan dan janji uji dulu, baru klinik.
    await _psql('''
delete from public.appointment_notes where appointment_id in (select a.id from public.appointments a
  join public.clinics c on c.id = a.clinic_id where c.name like 'Klinik Uji Balapan $stamp-%');
delete from public.appointments where clinic_id in (select id from public.clinics where name like 'Klinik Uji Balapan $stamp-%');
delete from public.clinics where name like 'Klinik Uji Balapan $stamp-%';
delete from auth.users where email like 'race$stamp-%@contoh.test' or email like 'raceowner$stamp-%@contoh.test';
''');
  });

  test('10 pasien memesan slot yang sama serentak: tepat 1 berhasil, 9 slot_taken', () async {
    final slot = _slot(6);
    final results = await Future.wait([
      for (final c in clients.take(10))
        _attempt(c.rpc('book', params: {'p_doctor': doctors[0], 'p_starts_at': slot, 'p_complaint': null})),
    ]);
    expect(results.where((r) => r == 'ok'), hasLength(1), reason: '$results');
    expect(results.where((r) => r == 'slot_taken'), hasLength(9), reason: '$results');

    final active = await _psql(
        "select count(*) from public.appointments where doctor_id = '${doctors[0]}' and starts_at = '$slot' "
        "and status not in ('cancelled', 'no_show')");
    expect(active, '1');
  });

  test('1 pasien memesan 5 slot di 5 klinik dan hari berbeda serentak: tepat 3 berhasil', () async {
    final c = clients[10];
    final results = await Future.wait([
      for (var i = 0; i < 5; i++)
        _attempt(c.rpc('book', params: {'p_doctor': doctors[i], 'p_starts_at': _slot(1 + i), 'p_complaint': 'Uji'})),
    ]);
    expect(results.where((r) => r == 'ok'), hasLength(3), reason: '$results');
    expect(results.where((r) => r == 'limit_active'), hasLength(2), reason: '$results');

    final own = await c.from('appointments').select('id').eq('status', 'confirmed');
    expect(own, hasLength(3));
  });
}
