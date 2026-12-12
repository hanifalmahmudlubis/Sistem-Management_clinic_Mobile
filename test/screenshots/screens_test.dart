@Tags(['screenshots'])
library;

// Membuat tangkapan layar untuk README. Jalankan dari akar proyek:
//   KLINIKKU_SCREENSHOTS=1 flutter test --tags screenshots --update-goldens test/screenshots
// Tanpa KLINIKKU_SCREENSHOTS tes ini dilewati, jadi `flutter test --exclude-tags integration` tidak terpengaruh.
// Hasilnya ke docs/screenshots/*.png (390x844 dp, rasio piksel 2, font Plus Jakarta Sans dan ikon Material asli).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/links.dart';
import 'package:klinikku/core/prescription_pdf.dart';
import 'package:klinikku/core/theme.dart';
import 'package:klinikku/data/admin_repository.dart';
import 'package:klinikku/data/auth_repository.dart';
import 'package:klinikku/data/catalog_repository.dart';
import 'package:klinikku/data/clinic_repository.dart';
import 'package:klinikku/data/doctor_repository.dart';
import 'package:klinikku/data/patient_repository.dart';
import 'package:klinikku/models/account.dart';
import 'package:klinikku/models/appointment.dart' show QueueView;
import 'package:klinikku/models/clinic.dart';
import 'package:klinikku/models/clinic_ops.dart';
import 'package:klinikku/models/doctor_work.dart';
import 'package:klinikku/models/partner.dart';
import 'package:klinikku/router.dart';
import 'package:klinikku/state/booking_draft.dart';
import 'package:klinikku/state/session.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../fakes/browse_harness.dart';
import '../fakes/fake_admin_repository.dart';
import '../fakes/fake_auth_repository.dart';
import '../fakes/fake_clinic_repository.dart';
import '../fakes/fake_doctor_repository.dart';
import '../fakes/fake_catalog_repository.dart';
import '../fakes/fake_patient_repository.dart';

Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    final bytes = File(p).readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(Uint8List.fromList(bytes))));
  }
  await loader.load();
}

String _flutterRoot() {
  final exe = Platform.resolvedExecutable; // .../bin/cache/artifacts/engine/.../flutter_tester(.exe)
  final i = exe.replaceAll('\\', '/').indexOf('/bin/cache/');
  return exe.substring(0, i);
}

class _RichCatalog extends FakeCatalogRepository {
  @override
  Future<List<Specialty>> specialties() async => const [
    Specialty(id: 1, name: 'Umum'),
    Specialty(id: 2, name: 'Anak'),
    Specialty(id: 3, name: 'Gigi'),
    Specialty(id: 4, name: 'Kandungan'),
    Specialty(id: 5, name: 'Kulit dan Kelamin'),
    Specialty(id: 6, name: 'Mata'),
  ];
}

FakeCatalogRepository _catalog() => _RichCatalog()
  ..clinics = const [
    fakeClinic,
    ClinicSummary(
      id: 'c2',
      name: 'Klinik Utama Bunda Sejahtera',
      kind: 'utama',
      address: 'Jl. Setia Budi No. 20',
      district: 'Medan Selayang',
      openToday: true,
      ratingAvg: 4.8,
      ratingCount: 31,
      specialties: ['Kandungan', 'Anak'],
    ),
    ClinicSummary(
      id: 'c3',
      name: 'Klinik Pratama Sinar Kasih',
      kind: 'pratama',
      address: 'Jl. Sisingamangaraja No. 8',
      district: 'Medan Kota',
      openToday: false,
      specialties: ['Umum'],
    ),
  ];

final bool _skip = Platform.environment['KLINIKKU_SCREENSHOTS'] == null;

void main() {
  const size = Size(780, 1688); // 390x844 dp pada rasio piksel 2

  // Tes biasanya menggambar bayangan keras tanpa blur; untuk tangkapan layar pakai bayangan lembut asli.
  void softShadows() => debugDisableShadows = false;
  void hardShadows() => debugDisableShadows = true; // invarian tes: harus dikembalikan sebelum tes selesai

  setUpAll(() async {
    if (_skip) return;
    await _loadFont('PlusJakartaSans', [
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold'])
        'assets/fonts/PlusJakartaSans/PlusJakartaSans-$w.ttf',
    ]);
    await _loadFont('MaterialIcons', ['${_flutterRoot()}/bin/cache/artifacts/material_fonts/materialicons-regular.otf']);
  });

  Future<void> shot(
    WidgetTester tester,
    String name, {
    String initial = '/',
    bool signedIn = false,
    Brightness brightness = Brightness.light,
    double textScale = 1.0,
    FakePatientRepository? patient,
    Future<void> Function(WidgetTester, Harness)? after,
    Size logical = const Size(390, 844),
    double dpr = 2,
  }) async {
    softShadows();
    final h = await pump(
      tester,
      initial: initial,
      signedIn: signedIn,
      brightness: brightness,
      textScale: textScale,
      patient: patient,
      catalog: _catalog(),
      clock: () => testNow,
    );
    tester.view.devicePixelRatio = dpr;
    tester.view.physicalSize = logical * dpr;
    await tester.pumpAndSettle();
    await after?.call(tester, h);
    expect(h.router, isNotNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../docs/screenshots/$name.png'));
    hardShadows();
  }

  Future<void> partnerShot(
    WidgetTester tester,
    String name, {
    required AuthSnapshot snapshot,
    required String initial,
    required List<SingleChildWidget> providers,
  }) async {
    softShadows();
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final auth = FakeAuthRepository()..snapshot = snapshot;
    final session = Session(auth);
    final router = buildRouter(session, initialLocation: initial, clock: () => testNow);
    addTearDown(router.dispose);
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AuthRepository>.value(value: auth),
          Provider<CatalogRepository>.value(value: _catalog()),
          Provider<PatientRepository>.value(value: FakePatientRepository()),
          ChangeNotifierProvider<BookingDraft>.value(value: BookingDraft(store: MemoryDraftStore())),
          Provider<PdfSharer>.value(value: (bytes, n) async {}),
          Provider<UrlOpener>.value(value: (u) async => true),
          ...providers,
          ChangeNotifierProvider<Session>.value(value: session),
        ],
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          routerConfig: router,
          theme: buildTheme(Brightness.light),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../docs/screenshots/$name.png'));
    hardShadows();
  }

  AuthSnapshot partner(Role r) => fakeSnapshot(methods: const {'password', 'totp'}, aal2: true, totpFactorId: 'f1', role: r, consent: false);

  FakePatientRepository withVisit({String status = 'confirmed', int? queueNo}) =>
      FakePatientRepository()..appointments = [fakeAppointment(startsAt: DateTime.utc(2026, 12, 11, 9), status: status, queueNo: queueNo)];

  testWidgets('beranda tamu', (t) => shot(t, 'beranda-tamu'), skip: _skip);
  testWidgets('beranda lanskap', (t) => shot(t, 'beranda-lanskap', logical: const Size(844, 390), signedIn: true, patient: withVisit()), skip: _skip);
  testWidgets('beranda tablet', (t) => shot(t, 'beranda-tablet', logical: const Size(1024, 1366), dpr: 1, signedIn: true, patient: withVisit()), skip: _skip);
  testWidgets('beranda masuk dengan janji berikutnya', (t) => shot(t, 'beranda-masuk', signedIn: true, patient: withVisit()), skip: _skip);
  testWidgets('hasil pencarian', (t) => shot(t, 'pencarian', initial: '/cari'), skip: _skip);
  testWidgets('detail klinik', (t) => shot(t, 'klinik', initial: '/klinik/c1'), skip: _skip);
  testWidgets('layar booking', (t) => shot(t, 'booking', initial: '/janji/pilih?dokter=dr1', signedIn: true), skip: _skip);
  testWidgets(
    'detail janji dengan tiket',
    (t) {
      final repo = withVisit(status: 'checked_in', queueNo: 12);
      return shot(
        t,
        'janji-tiket',
        initial: '/janji/a1',
        signedIn: true,
        patient: repo,
        after: (t, h) async {
          repo.queue.add(QueueView.compute(myNo: 12, currentNo: 9, waitingNos: [10, 11, 12]));
          await t.pump();
          await t.pump();
        },
      );
    },
    skip: _skip,
  );
  testWidgets('masuk', (t) => shot(t, 'masuk', initial: '/masuk'), skip: _skip);
  testWidgets('akun', (t) => shot(t, 'akun', initial: '/akun', signedIn: true), skip: _skip);
  testWidgets('beranda gelap', (t) => shot(t, 'beranda-gelap', brightness: Brightness.dark, signedIn: true, patient: withVisit()), skip: _skip);
  testWidgets('klinik teks besar', (t) => shot(t, 'klinik-teks-besar', initial: '/klinik/c1', textScale: 1.6), skip: _skip);

  ClinicAppointment ca(String id, String patient, int hour, String status, {int? no, String doctor = 'dr. Andalas'}) {
    final st = DateTime.utc(2026, 12, 11, hour);
    return ClinicAppointment(
      id: id,
      doctorId: 'd1',
      doctorName: doctor,
      patientName: patient,
      patientPhone: '081234567890',
      startsAt: st,
      endsAt: st.add(const Duration(minutes: 15)),
      status: status,
      isWalkIn: false,
      queueNo: no,
    );
  }

  testWidgets('mitra: klinik hari ini', (t) {
    final repo = FakeClinicRepository(clinic: approvedClinic)
      ..now = testNow
      ..doctorList = [
        const StaffDoctor(id: 'd1', name: 'dr. Andalas', specialtyId: 1, specialty: 'Umum', fee: 150000, status: DoctorStatus.approved),
      ]
      ..appts = [
        ca('a1', 'Siti Aminah', 3, 'in_progress', no: 1),
        ca('a2', 'Budi Santoso', 3, 'checked_in', no: 2),
        ca('a3', 'Rina Hasibuan', 4, 'confirmed'),
        ca('a4', 'Dedi Nasution', 5, 'confirmed'),
      ];
    return partnerShot(t, 'mitra-hari-ini', snapshot: partner(Role.clinic), initial: '/mitra/hari-ini', providers: [Provider<ClinicRepository>.value(value: repo)]);
  }, skip: _skip);

  testWidgets('mitra: antrean dokter', (t) {
    QueueEntry q(String id, String name, String status, {int? no, int hour = 3}) =>
        QueueEntry(id: id, patientName: name, startsAt: DateTime.utc(2026, 12, 11, hour), status: status, queueNo: no, queuePos: no);
    final repo = FakeDoctorRepository()
      ..queue = [
        q('a1', 'Budi Santoso', 'in_progress', no: 1),
        q('a2', 'Citra Dewi', 'checked_in', no: 2),
        q('a3', 'Dedi Hasibuan', 'checked_in', no: 3),
        q('a4', 'Eka Nasution', 'confirmed', hour: 5),
      ];
    return partnerShot(t, 'dokter-antrean', snapshot: partner(Role.doctor), initial: '/dokter', providers: [Provider<DoctorRepository>.value(value: repo)]);
  }, skip: _skip);

  testWidgets('admin: ringkasan', (t) => partnerShot(t, 'admin-ringkasan', snapshot: partner(Role.admin), initial: '/admin', providers: [Provider<AdminRepository>.value(value: FakeAdminRepository())]), skip: _skip);
}
