import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:klinikku/core/links.dart';
import 'package:klinikku/data/auth_repository.dart';
import 'package:klinikku/data/catalog_repository.dart';
import 'package:klinikku/data/patient_repository.dart';
import 'package:klinikku/core/prescription_pdf.dart';
import 'package:klinikku/state/booking_draft.dart';
import 'package:klinikku/data/clinic_repository.dart';
import 'package:klinikku/models/account.dart';
import 'package:klinikku/models/partner.dart';
import 'package:klinikku/router.dart';
import 'package:klinikku/state/session.dart';
import 'package:provider/provider.dart';

import '../fakes/fake_auth_repository.dart';
import '../fakes/fake_catalog_repository.dart';
import '../fakes/fake_patient_repository.dart';
import '../fakes/fake_clinic_repository.dart';

String loc(GoRouter r) => r.routeInformationProvider.value.uri.toString();

/// Calon mitra yang sudah lolos password + authenticator (peran masih user).
AuthSnapshot partnerSnapshot({Role role = Role.user}) =>
    fakeSnapshot(methods: const {'password', 'totp'}, aal2: true, totpFactorId: 'f1', role: role, consent: false);

class H {
  final GoRouter router;
  final FakeClinicRepository clinic;
  final FakeAuthRepository auth;
  H(this.router, this.clinic, this.auth);
}

Future<H> pumpPartner(
  WidgetTester tester, {
  required String initial,
  FakeClinicRepository? clinic,
  AuthSnapshot? snapshot,
  DateTime Function()? clock,
}) async {
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = FakeAuthRepository()..snapshot = snapshot ?? partnerSnapshot();
  final repo = clinic ?? FakeClinicRepository();
  final session = Session(auth);
  final router = buildRouter(session, initialLocation: initial, clock: clock);
  addTearDown(router.dispose);
  addTearDown(session.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<AuthRepository>.value(value: auth),
        Provider<CatalogRepository>.value(value: FakeCatalogRepository()),
        Provider<PatientRepository>.value(value: FakePatientRepository()),
        ChangeNotifierProvider<BookingDraft>.value(value: BookingDraft(store: MemoryDraftStore())),
        Provider<PdfSharer>.value(value: (bytes, name) async {}),
        Provider<ClinicRepository>.value(value: repo),
        Provider<UrlOpener>.value(value: (u) async => true),
        ChangeNotifierProvider<Session>.value(value: session),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return H(router, repo, auth);
}

Future<void> enter(WidgetTester tester, String key, String text) async {
  final f = find.byKey(Key(key));
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
}

Future<void> choose(WidgetTester tester, String key, String option) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

OwnClinic clinicWith({
  ClinicStatus status = ClinicStatus.approved,
  String? reason,
  DateTime? licenseExpiresOn,
}) => OwnClinic(
  id: 'c1',
  status: status,
  statusReason: reason,
  name: 'Klinik Uji Sejahtera',
  kind: 'pratama',
  address: 'Jl. Uji No. 1',
  district: 'Medan Baru',
  phone: '0611234567',
  licenseExpiresOn: licenseExpiresOn,
  license: approvedClinic.license,
);

void main() {
  testWidgets('formulir tiga langkah menyimpan draf di setiap langkah lalu mengajukan', (tester) async {
    final h = await pumpPartner(tester, initial: '/mitra/mulai');
    expect(h.clinic.calls.take(2), ['myClinic', 'startClinic:']);
    expect(find.text('Langkah 1 dari 3'), findsOneWidget);

    // Langkah 1 tidak tersimpan bila wajib kosong.
    await tapKey(tester, 'next');
    expect(h.clinic.saves, isEmpty);

    await enter(tester, 'name', 'Klinik Uji Sejahtera');
    await choose(tester, 'kind', 'Pratama');
    await enter(tester, 'address', 'Jl. Uji No. 1');
    await choose(tester, 'district', 'Medan Baru');
    await enter(tester, 'phone', '061-123 4567');
    await tapKey(tester, 'next');
    expect(h.clinic.saves, hasLength(1));
    expect(h.clinic.saves[0], containsPair('name', 'Klinik Uji Sejahtera'));
    expect(h.clinic.saves[0], containsPair('kind', 'pratama'));
    expect(h.clinic.saves[0], containsPair('district', 'Medan Baru'));
    expect(h.clinic.saves[0], containsPair('phone', '0611234567'));
    expect(find.text('Langkah 2 dari 3'), findsOneWidget);

    await enter(tester, 'license_no', 'UJI/IZIN/1');
    await enter(tester, 'license_expires_on', '31-12-2027');
    await enter(tester, 'nib', '1234 5678 90123');
    await enter(tester, 'pj_name', 'dr. Uji PJ');
    await enter(tester, 'pj_sip', 'UJI/SIP/PJ');
    await enter(tester, 'pj_sip_expires_on', '30-06-2027');
    await tapKey(tester, 'next');
    expect(h.clinic.saves, hasLength(2));
    expect(h.clinic.saves[1], {
      'license_no': 'UJI/IZIN/1',
      'license_expires_on': '2027-12-31',
      'nib': '1234567890123',
      'pj_name': 'dr. Uji PJ',
      'pj_sip': 'UJI/SIP/PJ',
      'pj_sip_expires_on': '2027-06-30',
    });
    expect(find.text('Langkah 3 dari 3'), findsOneWidget);

    await enter(tester, 'contact_name', 'Uji Kontak');
    await enter(tester, 'contact_phone', '0812 0000 0001');
    await tapKey(tester, 'submit');
    expect(find.text('Centang pernyataan bahwa data benar.'), findsOneWidget);
    expect(h.clinic.calls, isNot(contains('submit')));

    await tapKey(tester, 'declared');
    await tapKey(tester, 'submit');
    expect(h.clinic.saves, hasLength(3));
    expect(h.clinic.saves[2], {'contact_name': 'Uji Kontak', 'contact_phone': '081200000001', 'declared': true});
    expect(h.clinic.calls, contains('submit'));
    expect(loc(h.router), '/mitra/status');
    expect(find.text('Menunggu pemeriksaan admin'), findsOneWidget);
  });

  testWidgets('NIB yang bukan 13 angka tidak disimpan', (tester) async {
    final h = await pumpPartner(
      tester,
      initial: '/mitra/mulai',
      clinic: FakeClinicRepository(clinic: clinicWith(status: ClinicStatus.draft)),
    );
    await tapKey(tester, 'next');
    expect(h.clinic.saves, hasLength(1));
    await enter(tester, 'nib', '12345');
    await tapKey(tester, 'next');
    expect(h.clinic.saves, hasLength(1));
    expect(find.text('NIB harus 13 angka'), findsOneWidget);
  });

  testWidgets('alasan penolakan dari admin tampil di layar status', (tester) async {
    await pumpPartner(
      tester,
      initial: '/mitra/status',
      clinic: FakeClinicRepository(
        clinic: clinicWith(status: ClinicStatus.rejected, reason: 'Data tidak dapat diverifikasi'),
      ),
    );
    expect(find.text('Ditolak'), findsOneWidget);
    expect(find.text('Data tidak dapat diverifikasi'), findsOneWidget);
    expect(find.text('Lanjutkan pendaftaran'), findsNothing);
  });

  testWidgets('perlu perbaikan: alasan tampil dan pendaftaran bisa dilanjutkan', (tester) async {
    final h = await pumpPartner(
      tester,
      initial: '/mitra/status',
      clinic: FakeClinicRepository(
        clinic: clinicWith(status: ClinicStatus.needsRevision, reason: 'Nomor izin tidak terbaca'),
      ),
    );
    expect(find.text('Perlu perbaikan'), findsOneWidget);
    expect(find.text('Nomor izin tidak terbaca'), findsOneWidget);
    await tapKey(tester, 'continue');
    expect(loc(h.router), '/mitra/mulai');
    expect(find.text('Nomor izin tidak terbaca'), findsOneWidget, reason: 'alasan juga tampil di formulir');
  });

  testWidgets('nama dan alamat klinik approved hanya bisa diajukan sebagai usulan', (tester) async {
    final repo = FakeClinicRepository(clinic: clinicWith());
    await pumpPartner(tester, initial: '/mitra/profil', snapshot: partnerSnapshot(role: Role.clinic), clinic: repo);

    // Nama dan alamat tampil sebagai teks, bukan kolom isian bebas.
    expect(find.text('Klinik Uji Sejahtera'), findsWidgets);
    expect(find.widgetWithText(TextField, 'Klinik Uji Sejahtera'), findsNothing);
    expect(find.widgetWithText(TextField, 'Jl. Uji No. 1'), findsNothing);

    // Telepon kantor dan koordinat juga tidak bisa diubah langsung.
    expect(find.byKey(const Key('phone')), findsNothing);
    expect(find.widgetWithText(TextField, '0611234567'), findsNothing);

    // Hanya deskripsi (dan jam buka) disimpan langsung.
    await enter(tester, 'description', 'Buka setiap hari');
    await tapKey(tester, 'save_profile');
    expect(repo.profileUpdates.single.keys, ['description']);

    await tapKey(tester, 'open_change');
    await enter(tester, 'change_name', 'Klinik Uji Sejahtera Baru');
    await enter(tester, 'change_address', 'Jl. Uji Baru No. 2');
    await tapKey(tester, 'send_change');
    expect(repo.changes.single, {'name': 'Klinik Uji Sejahtera Baru', 'address': 'Jl. Uji Baru No. 2'});
    const notice = 'Usulan perubahan menunggu pemeriksaan admin. Data lama tetap tampil sampai disetujui.';
    await tester.scrollUntilVisible(find.text(notice), -300, scrollable: find.byType(Scrollable).first);
    expect(find.text(notice), findsOneWidget);
    expect(repo.clinic!.name, 'Klinik Uji Sejahtera', reason: 'data lama tetap sampai admin menyetujui');
    expect(find.byKey(const Key('open_change')), findsNothing);
  });

  testWidgets('telepon kantor dan koordinat diajukan sebagai usulan yang menunggu admin', (tester) async {
    final repo = FakeClinicRepository(clinic: clinicWith());
    final h = await pumpPartner(
      tester,
      initial: '/mitra/profil',
      snapshot: partnerSnapshot(role: Role.clinic),
      clinic: repo,
    );
    await tapKey(tester, 'open_change');
    expect(find.text('Perubahan di bawah dikirim sebagai usulan dan menunggu persetujuan admin.'), findsOneWidget);
    await enter(tester, 'change_phone', '061-999 0000');
    await enter(tester, 'change_lat', '3,61');
    await enter(tester, 'change_lng', '98.68');
    await tapKey(tester, 'send_change');
    expect(repo.changes.single, {'phone': '0619990000', 'lat': 3.61, 'lng': 98.68});
    expect(repo.profileUpdates, isEmpty, reason: 'tidak ada perubahan langsung');
    expect(repo.clinic!.phone, '0611234567', reason: 'telepon lama tetap sampai admin menyetujui');

    h.router.go('/mitra/status');
    await tester.pumpAndSettle();
    expect(find.text('Usulan perubahan data menunggu pemeriksaan admin.'), findsOneWidget);
  });

  group('peringatan izin', () {
    // Kamis 10 Desember 2026, 10.00 WIB.
    DateTime now() => DateTime.utc(2026, 12, 10, 3);

    testWidgets('muncul pada sisa 30 hari', (tester) async {
      await pumpPartner(
        tester,
        initial: '/mitra/status',
        snapshot: partnerSnapshot(role: Role.clinic),
        clock: now,
        clinic: FakeClinicRepository(clinic: clinicWith(licenseExpiresOn: DateTime.utc(2027, 1, 9))),
      );
      expect(find.text('Izin klinik berakhir dalam 30 hari'), findsOneWidget);
    });

    testWidgets('tidak muncul pada sisa 31 hari', (tester) async {
      await pumpPartner(
        tester,
        initial: '/mitra/status',
        snapshot: partnerSnapshot(role: Role.clinic),
        clock: now,
        clinic: FakeClinicRepository(clinic: clinicWith(licenseExpiresOn: DateTime.utc(2027, 1, 10))),
      );
      expect(find.textContaining('Izin klinik berakhir'), findsNothing);
    });
  });

  testWidgets('tamu yang membuka halaman mitra diarahkan ke login mitra', (tester) async {
    final h = await pumpPartner(tester, initial: '/mitra/status', snapshot: const AuthSnapshot.guest());
    expect(loc(h.router), '/mitra/masuk?next=%2Fmitra%2Fstatus');
  });

  testWidgets('mitra yang tertahan di sesi kode email bisa keluar dari layar login mitra', (tester) async {
    final h = await pumpPartner(
      tester,
      initial: '/mitra/masuk',
      snapshot: fakeSnapshot(methods: const {'otp'}, role: Role.clinic),
    );
    expect(loc(h.router), startsWith('/mitra/masuk'));
    await tapKey(tester, 'sign_out');
    expect(h.auth.calls, contains('signOut'));
  });

  testWidgets('kode undangan dokter: salah tampil pesan aman, benar menghubungkan akun', (tester) async {
    final repo = FakeClinicRepository()..acceptResult = 'invite_invalid';
    final h = await pumpPartner(tester, initial: '/undangan-dokter', clinic: repo);
    await enter(tester, 'code', 'abcd2345');
    await tapKey(tester, 'submit');
    expect(repo.calls.last, 'acceptInvite:ABCD2345');
    expect(find.textContaining('Kode undangan salah'), findsOneWidget);

    repo.acceptResult = 'accepted';
    h.auth.snapshot = partnerSnapshot(role: Role.doctor);
    await tapKey(tester, 'submit');
    expect(loc(h.router), '/');
  });

  testWidgets('klinik membuat kode undangan untuk dokternya', (tester) async {
    final repo = FakeClinicRepository(clinic: clinicWith())
      ..doctorList = [
        const StaffDoctor(id: 'd1', name: 'dr. Uji Andalas', specialtyId: 1, specialty: 'Umum'),
      ];
    await pumpPartner(tester, initial: '/mitra/dokter', snapshot: partnerSnapshot(role: Role.clinic), clinic: repo);
    expect(find.text('dr. Uji Andalas'), findsOneWidget);
    expect(find.text('Menunggu pemeriksaan admin'), findsOneWidget);
    await tapKey(tester, 'invite_d1');
    expect(repo.calls, contains('createInvite:d1'));
    expect(find.text('K7M2QXAB'), findsOneWidget);
  });

  testWidgets('klinik approved menyimpan jam buka langsung, tanpa usulan', (tester) async {
    final repo = FakeClinicRepository(clinic: clinicWith());
    await pumpPartner(tester, initial: '/mitra/profil', snapshot: partnerSnapshot(role: Role.clinic), clinic: repo);
    await tapKey(tester, 'add_1');
    await tapKey(tester, 'save_hours');
    expect(repo.profileUpdates.single.keys, ['opening_hours']);
    expect(repo.changes, isEmpty);
  });
}
