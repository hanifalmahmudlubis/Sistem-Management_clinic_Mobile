@Tags(['integration'])
library;

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/errors.dart';
import 'package:klinikku/core/ops_logic.dart' show DraftLine;
import 'package:klinikku/core/wib.dart';
import 'package:klinikku/data/admin_repository.dart';
import 'package:klinikku/data/auth_repository.dart';
import 'package:klinikku/data/catalog_repository.dart';
import 'package:klinikku/data/clinic_repository.dart';
import 'package:klinikku/data/doctor_repository.dart';
import 'package:klinikku/data/patient_repository.dart';
import 'package:klinikku/models/admin.dart';
import 'package:klinikku/models/clinic.dart' show ClinicFilter, TimeRange;
import 'package:klinikku/models/doctor_work.dart';
import 'package:klinikku/models/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show FactorType, PostgrestException, SupabaseClient;

import 'helpers.dart';

/// SQL sebagai postgres di kontainer database lokal (tanpa kunci service_role), hanya untuk fixture, pemeriksaan
/// keadaan DB, dan pembersihan.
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

/// Alur lengkap satu klinik dari pendaftaran sampai dibekukan, lewat API seperti aplikasi. Yang dikerjakan lewat psql
/// (karena memang bukan jalur API aplikasi): pembuatan akun admin (lalu TOTP lewat API), dan pembersihan.
void main() {
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final rnd = Random.secure();
  String random(int n, String alphabet) =>
      List.generate(n, (_) => alphabet[rnd.nextInt(alphabet.length)]).join();
  // Password acak per eksekusi, hanya untuk akun uji yang dihapus di akhir.
  final password = random(24, 'abcdefghijkmnpqrstuvwxyz23456789');
  final clinicEmail = 'flkli$stamp@contoh.test';
  final doctorEmail = 'fldok$stamp@contoh.test';
  final patientEmail = 'flpas$stamp@contoh.test';
  final rivalEmail = 'flriv$stamp@contoh.test';
  final adminEmail = 'fladm$stamp@contoh.test';
  final emails =
      "'$clinicEmail', '$doctorEmail', '$patientEmail', '$rivalEmail', '$adminEmail'";
  final clinicName = 'Klinik Uji Alur Lengkap $stamp';
  const complaint = 'KELUHAN ALUR LENGKAP RAHASIA';
  const mapsPhone = 'Telepon dari Google Maps';

  final clients = <SupabaseClient>[];
  final authRepos = <SupabaseAuthRepository>[];
  late SupabaseClient clinicClient,
      doctorClient,
      adminClient,
      guestClient,
      patientClient,
      rivalClient;

  SupabaseClient track(SupabaseClient c) {
    clients.add(c);
    return c;
  }

  /// Aman dijalankan berulang dan tahan setUp yang gagal di tengah: semuanya dikunci pada `stamp`. Tabel anak dihapus
  /// eksplisit karena peran replika mematikan FK (rekam medis, tagihan, dan log audit tidak bisa dihapus lewat jalur
  /// biasa). Baris audit_logs yang dibuat tes ini ikut dihapus agar `supabase test db` tetap hijau sesudahnya.
  Future<void> cleanup() async {
    for (final r in authRepos) {
      await r.dispose();
    }
    for (final c in clients) {
      await c.dispose();
    }
    const cl = "(select id from public.clinics where name = '%N')";
    const dr =
        "(select d.id from public.doctors d join public.clinics c on c.id = d.clinic_id where c.name = '%N')";
    const ap =
        "(select a.id from public.appointments a join public.clinics c on c.id = a.clinic_id where c.name = '%N')";
    const inv =
        "(select i.id from public.invoices i join public.clinics c on c.id = i.clinic_id where c.name = '%N')";
    String n(String s) => s.replaceAll('%N', clinicName);
    await _psql('''
set session_replication_role = replica;
delete from public.audit_logs
  where actor_id in (select id from auth.users where email in ($emails))
     or target_id in (${n(cl)}) or target_id in (${n(dr)}) or target_id in (${n(inv)});
delete from public.abuse_reports where clinic_id in (${n(cl)}) or review_id in (select r.id from public.reviews r where r.clinic_id in (${n(cl)}));
delete from public.reviews where clinic_id in (${n(cl)});
delete from public.record_addenda where record_id in (select m.id from public.medical_records m where m.appointment_id in (${n(ap)}));
delete from public.medical_records where appointment_id in (${n(ap)});
delete from public.invoice_items where invoice_id in (${n(inv)});
delete from public.invoices where clinic_id in (${n(cl)});
delete from public.invoice_counters where clinic_id in (${n(cl)});
delete from public.notifications where appointment_id in (${n(ap)});
delete from public.appointment_notes where appointment_id in (${n(ap)});
delete from public.appointments where clinic_id in (${n(cl)});
delete from public.queue_states where doctor_id in (${n(dr)});
delete from public.doctor_time_off where doctor_id in (${n(dr)});
delete from public.doctor_sessions where doctor_id in (${n(dr)});
delete from public.doctor_invites where doctor_id in (${n(dr)});
delete from public.doctor_licenses where doctor_id in (${n(dr)});
delete from public.doctors where clinic_id in (${n(cl)});
delete from public.services where clinic_id in (${n(cl)});
delete from public.clinic_checks where clinic_id in (${n(cl)});
delete from public.clinic_changes where clinic_id in (${n(cl)});
delete from public.clinic_licenses where clinic_id in (${n(cl)});
delete from public.clinics where name = '$clinicName';
delete from public.invite_attempts where user_id in (select id from auth.users where email in ($emails));
set session_replication_role = origin;
delete from auth.users where email in ($emails);
''');
  }

  tearDownAll(cleanup);

  /// Mitra: daftar -> kode email -> masuk password -> authenticator (sesi kuat), persis alur aplikasi.
  Future<SupabaseClient> partner(String email) async {
    final c = track(newClient());
    final repo = SupabaseAuthRepository(c);
    authRepos.add(repo);
    await repo.signUpPartner(email, password);
    await repo.verifyPartnerEmail(email, await readCode(email));
    await repo.signInPartner(email, password);
    final setup = await repo.enrollTotp();
    await repo.verifyTotp(setup.factorId, totp(setup.secret));
    return c;
  }

  /// Pasien: kode email -> lengkapi profil (tanpa password).
  Future<SupabaseClient> patient(
    String email,
    String name,
    String phone,
  ) async {
    final c = track(newClient());
    final repo = SupabaseAuthRepository(c);
    authRepos.add(repo);
    await repo.sendEmailCode(email);
    await repo.verifyEmailCode(email, await readCode(email));
    await repo.completeProfile(fullName: name, phone: phone, consent: true);
    return c;
  }

  /// Di setiap tahap: klinik dan admin tidak membaca satu pun rekam medis atau keluhan, walau barisnya ada di DB.
  Future<void> expectBlind(
    String stage, {
    required int records,
    required int notes,
  }) async {
    final byClinic =
        "from public.appointments a join public.clinics c on c.id = a.clinic_id where c.name = '$clinicName'";
    expect(
      await _psql(
        "select count(*) from public.medical_records m where m.appointment_id in (select a.id $byClinic)",
      ),
      '$records',
      reason: '$stage: rekam medis di DB',
    );
    expect(
      await _psql(
        "select count(*) from public.appointment_notes where appointment_id in (select a.id $byClinic)",
      ),
      '$notes',
      reason: '$stage: keluhan di DB',
    );
    for (final entry in {
      'klinik': clinicClient,
      'admin': adminClient,
    }.entries) {
      expect(
        await entry.value.from('medical_records').select('id'),
        isEmpty,
        reason: '$stage: ${entry.key} membaca rekam medis',
      );
      expect(
        await entry.value.from('appointment_notes').select('appointment_id'),
        isEmpty,
        reason: '$stage: ${entry.key} membaca keluhan',
      );
    }
  }

  test(
    'klinik daftar -> admin setujui -> dokter -> tamu lihat slot -> booking -> check-in -> periksa -> tagihan -> ulasan -> dibekukan',
    () async {
      {
        // --- Fixture: admin dibuat lewat psql, lalu sesi kuat lewat API (password + authenticator). ---
        final adminId = await _psql('select gen_random_uuid()');
        await _psql('''
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at, confirmation_token, recovery_token,
  email_change, email_change_token_new, email_change_token_current, phone_change, phone_change_token,
  reauthentication_token)
values ('$adminId', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '$adminEmail',
  extensions.crypt('$password', extensions.gen_salt('bf')), now(), '{"provider":"email","providers":["email"]}',
  '{}', now(), now(), '', '', '', '', '', '', '', '');
insert into auth.identities (provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
values ('$adminId', '$adminId', jsonb_build_object('sub', '$adminId', 'email', '$adminEmail', 'email_verified', true),
  'email', now(), now(), now());''');
        await setRole(adminEmail, 'admin');
        adminClient = track(newClient());
        await adminClient.auth.signInWithPassword(
          email: adminEmail,
          password: password,
        );
        final enroll = await adminClient.auth.mfa.enroll(
          factorType: FactorType.totp,
          issuer: 'KlinikKu',
        );
        await adminClient.auth.mfa.challengeAndVerify(
          factorId: enroll.id,
          code: totp(enroll.totp!.secret),
        );
        guestClient = track(newClient());
        final admin = SupabaseAdminRepository(adminClient);
        final guestCatalog = SupabaseCatalogRepository(guestClient);
        final guestPatient = SupabasePatientRepository(guestClient);

        // --- 1. Pemohon klinik mendaftar dan mengajukan permohonan ---
        clinicClient = await partner(clinicEmail);
        final clinic = SupabaseClinicRepository(clinicClient);
        final clinicId = await clinic.startClinic();
        final digits = '$stamp'.padLeft(13, '0');
        await clinic.saveDraft({
          'name': clinicName,
          'kind': 'pratama',
          'address': 'Jl. Contoh Alur Lengkap No. 1',
          'district': 'Medan Kota',
          'phone': '0615${digits.substring(7)}',
        });
        await clinic.saveDraft({
          'license_no': 'UJI/ALUR/$stamp',
          'license_expires_on': '2099-12-31',
          'pj_name': 'dr. Penanggung Jawab Uji',
          'pj_sip': 'UJI/SIP/PJ/$stamp',
          'pj_sip_expires_on': '2099-06-30',
        });
        await clinic.saveDraft({
          'nib': digits,
          'contact_name': 'Kontak Uji',
          'contact_phone': '0812${digits.substring(6)}',
          'declared': true,
        });
        await clinic.submit();
        expect(
          await _psql(
            "select status from public.clinics where id = '$clinicId'",
          ),
          'submitted',
        );
        expect(
          await adminClient.from('clinics').select('id').eq('id', clinicId),
          hasLength(1),
          reason: 'admin melihat pengajuan',
        );
        expect(
          await guestCatalog.search(ClinicFilter(query: clinicName)),
          isEmpty,
          reason: 'tamu belum melihat klinik yang diajukan',
        );
        await expectBlind('pengajuan', records: 0, notes: 0);

        // --- 2. Admin menyetujui dengan empat pemeriksaan ---
        await admin.decideClinic(
          clinicId,
          ClinicDecision.approved,
          checks: const ClinicChecks(
            license: true,
            nib: true,
            sip: true,
            phone: true,
            phoneSource: mapsPhone,
          ),
        );
        expect(
          await _psql(
            "select status from public.clinics where id = '$clinicId'",
          ),
          'approved',
        );
        expect(
          await _psql(
            "select role from public.profiles where id = (select owner_id from public.clinics where id = '$clinicId')",
          ),
          'clinic',
        );
        expect(
          await _psql(
            "select count(*) from public.audit_logs where action = 'clinic_approved' and target_id = '$clinicId'",
          ),
          '1',
        );
        final found = await guestCatalog.search(
          ClinicFilter(query: clinicName),
        );
        expect(found.map((c) => c.id), [
          clinicId,
        ], reason: 'tamu melihat klinik yang disetujui');
        await expectBlind('klinik disetujui', records: 0, notes: 0);

        // --- 3. Klinik menambah dokter, jadwal, dan mengundangnya; dokter menerima; admin menyetujui ---
        final specialtyId = (await guestCatalog.specialties()).first.id;
        final doctorId = await clinic.addDoctor({
          'name': 'dr. Uji Alur Lengkap',
          'specialty_id': specialtyId,
          'fee': 75000,
          'slot_minutes': 30,
          'email': doctorEmail,
          'sip': 'UJI/SIP/DOK/$stamp',
          'sip_expires_on': '2099-12-31',
        });
        expect(
          await _psql(
            "select status from public.doctors where id = '$doctorId'",
          ),
          'pending',
        );
        await clinic.saveDoctorSessions(doctorId, {
          for (var d = 1; d <= 7; d++) d: const [TimeRange('00:00', '23:59')],
        });
        expect(
          await _psql(
            "select count(*) from public.doctor_sessions where doctor_id = '$doctorId'",
          ),
          '7',
        );
        final inviteCode = await clinic.createInvite(doctorId);
        doctorClient = await partner(doctorEmail);
        await SupabaseClinicRepository(doctorClient).acceptInvite(inviteCode);
        expect(
          await _psql(
            "select (user_id is not null)::text from public.doctors where id = '$doctorId'",
          ),
          'true',
        );
        expect(
          await _psql(
            "select role from public.profiles where id = (select user_id from public.doctors where id = '$doctorId')",
          ),
          'doctor',
        );
        expect(
          (await guestCatalog.clinic(clinicId)).doctors,
          isEmpty,
          reason: 'dokter belum disetujui: belum tampil untuk tamu',
        );
        await admin.decideDoctor(doctorId, approve: true);
        expect(
          await _psql(
            "select status from public.doctors where id = '$doctorId'",
          ),
          'approved',
        );
        expect((await guestCatalog.clinic(clinicId)).doctors.map((d) => d.id), [
          doctorId,
        ]);
        await expectBlind('dokter disetujui', records: 0, notes: 0);

        // --- 4. Tamu melihat slot (panggilan anon) ---
        final today = wibDay(DateTime.now());
        final slots = await guestPatient.availableSlots(doctorId, today);
        expect(
          slots,
          isNotEmpty,
          reason:
              'slot kosong hari ini: tes ini butuh sisa waktu hari ini (WIB)',
        );
        final slot = slots.first;
        expect(slot.startsAt.isAfter(DateTime.now().toUtc()), isTrue);

        // --- 5. Dua pasien memesan slot yang sama ---
        patientClient = await patient(
          patientEmail,
          'Rahma Alur Uji',
          '081200009001',
        );
        rivalClient = await patient(
          rivalEmail,
          'Bayu Saingan Uji',
          '081200009002',
        );
        final pat = SupabasePatientRepository(patientClient);
        final apptId = await pat.book(
          doctorId: doctorId,
          startsAt: slot.startsAt,
          complaint: complaint,
        );
        expect(
          (await _expectFails(
            SupabasePatientRepository(
              rivalClient,
            ).book(doctorId: doctorId, startsAt: slot.startsAt),
          )).code,
          'slot_taken',
        );
        expect(
          await _psql(
            "select count(*) from public.appointments where doctor_id = '$doctorId' and starts_at = '${slot.startsAt.toIso8601String()}' and status = 'confirmed'",
          ),
          '1',
        );
        expect(
          (await guestPatient.availableSlots(
            doctorId,
            today,
          )).map((s) => s.startsAt),
          isNot(contains(slot.startsAt)),
        );
        final mine = await pat.myAppointments();
        expect(mine.single.id, apptId);
        final code = mine.single.bookingCode!;
        await expectBlind('booking', records: 0, notes: 1);

        // --- 6. Klinik check-in dengan kode ---
        // Slot bisa saja jatuh di hari WIB berikutnya bila tes berjalan tepat di tengah malam; check-in hanya hari ini.
        expect(
          wibDay(slot.startsAt),
          today,
          reason: 'slot pertama harus hari ini (WIB) agar bisa check-in',
        );
        expect(await clinic.checkIn(code), apptId);
        expect(
          await _psql(
            "select status || ':' || queue_no from public.appointments where id = '$apptId'",
          ),
          'checked_in:1',
        );
        await expectBlind('check-in', records: 0, notes: 1);

        // --- 7. Dokter memanggil, memeriksa, dan mengirim rekam medis; pasien membacanya ---
        final doc = SupabaseDoctorRepository(doctorClient);
        final now = DateTime.now().toUtc();
        expect((await doc.todayQueue(now)).waiting.map((e) => e.id), [apptId]);
        expect(await doc.callNext(), apptId);
        final view = await doc.patient(apptId, now);
        expect(view.windowOpen, isTrue);
        expect(view.complaint, complaint);
        await expectBlind('dokter memeriksa', records: 0, notes: 1);
        final recId = await doc.submitRecord(
          apptId,
          const RecordDraft(
            subjective: 'Batuk tiga hari',
            assessment: 'ISPA uji alur lengkap',
            plan: 'Istirahat',
            prescriptions: [
              PrescriptionLine(
                name: 'Parasetamol',
                dose: '3 x 1',
                instructions: 'Sesudah makan',
              ),
            ],
          ),
        );
        expect(
          await _psql(
            "select status from public.appointments where id = '$apptId'",
          ),
          'completed',
        );
        expect((await pat.record(recId)).assessment, 'ISPA uji alur lengkap');
        expect(await pat.myRecords(), hasLength(1));
        expect(
          await SupabasePatientRepository(rivalClient).myRecords(),
          isEmpty,
          reason: 'pasien lain tidak membaca rekam ini',
        );
        await expectBlind('rekam medis terkirim', records: 1, notes: 1);

        // --- 8. Klinik membuat tagihan dan melunasi; pasien melihatnya; laporan menjumlah ---
        final invoiceId = await clinic.createInvoice(apptId, const [
          DraftLine(name: 'Konsultasi dokter', price: 75000, qty: 1),
          DraftLine(name: 'Obat', price: 12500, qty: 2),
        ]);
        expect(
          await _psql(
            "select status || ':' || total from public.invoices where id = '$invoiceId'",
          ),
          'unpaid:100000',
        );
        await clinic.payInvoice(invoiceId, 'cash');
        expect(
          await _psql(
            "select status || ':' || method from public.invoices where id = '$invoiceId'",
          ),
          'paid:cash',
        );
        final invoice = await pat.invoiceFor(apptId);
        expect((invoice?.status, invoice?.total), ('paid', 100000));
        final report = await clinic.clinicReport(today, today);
        expect(report.single.completed, 1);
        expect(report.single.paidTotal, 100000);
        await expectBlind('tagihan lunas', records: 1, notes: 1);

        // --- 9. Pasien mengulas; tamu membaca tanpa identitas ---
        await pat.addReview(apptId, 5, 'Pelayanan ramah dan cepat.');
        final reviews = await guestCatalog.reviews(clinicId);
        expect(reviews, hasLength(1));
        expect(reviews.single.reviewerName, 'R*** A***');
        expect(reviews.single.toString(), isNot(contains('Rahma')));
        for (final col in ['user_id', 'appointment_id']) {
          try {
            await guestClient
                .from('reviews')
                .select(col)
                .eq('clinic_id', clinicId);
            fail('Tamu seharusnya tidak bisa memilih $col');
          } on PostgrestException catch (e) {
            expect(e.code, '42501', reason: col);
          }
        }
        expect((await guestCatalog.clinic(clinicId)).ratingCount, 1);
        await expectBlind('ulasan', records: 1, notes: 1);

        // --- 10. Admin membekukan klinik; tamu tidak melihatnya lagi ---
        await admin.suspend(clinicId, 'Uji alur lengkap $stamp');
        expect(
          await _psql(
            "select status from public.clinics where id = '$clinicId'",
          ),
          'suspended',
        );
        expect(
          await guestCatalog.search(ClinicFilter(query: clinicName)),
          isEmpty,
        );
        expect(
          (await _expectFails(guestCatalog.clinic(clinicId))).code,
          isNotEmpty,
        );
        expect(
          (await pat.record(recId)).id,
          recId,
          reason: 'pasien tetap membaca rekam medisnya sendiri',
        );
        await expectBlind('klinik dibekukan', records: 1, notes: 1);
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
