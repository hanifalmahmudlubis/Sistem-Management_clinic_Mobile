import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:klinikku/core/errors.dart';
import 'package:klinikku/core/prescription_pdf.dart';
import 'package:klinikku/data/auth_repository.dart';
import 'package:klinikku/data/doctor_repository.dart';
import 'package:klinikku/models/account.dart';
import 'package:klinikku/models/appointment.dart';
import 'package:klinikku/models/clinic.dart' show TimeRange;
import 'package:klinikku/models/clinic_ops.dart';
import 'package:klinikku/models/doctor_work.dart';
import 'package:klinikku/models/partner.dart';
import 'package:klinikku/models/record.dart';
import 'package:klinikku/router.dart';
import 'package:klinikku/state/booking_draft.dart';
import 'package:klinikku/state/session.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:klinikku/data/catalog_repository.dart';
import 'package:klinikku/data/patient_repository.dart';

import '../fakes/fake_auth_repository.dart';
import '../fakes/fake_catalog_repository.dart';
import '../fakes/fake_patient_repository.dart';
import '../fakes/fake_doctor_repository.dart';

String loc(GoRouter r) => r.routeInformationProvider.value.uri.toString();

/// Jumat 11 Desember 2026 10.00 WIB.
final now0 = DateTime.utc(2026, 12, 11, 3);

AuthSnapshot doctorSnapshot() => fakeSnapshot(
  methods: const {'password', 'totp'},
  aal2: true,
  totpFactorId: 'f1',
  role: Role.doctor,
  consent: false,
);

QueueEntry q(String id, String name, String status, {int? no, int? pos, DateTime? completedAt, int hour = 3}) =>
    QueueEntry(
      id: id,
      patientName: name,
      startsAt: DateTime.utc(2026, 12, 11, hour),
      status: status,
      queueNo: no,
      queuePos: pos ?? no,
      completedAt: completedAt,
    );

FakeDoctorRepository baseRepo() => FakeDoctorRepository()
  ..queue = [
    q('a1', 'Budi Santoso', 'in_progress', no: 1),
    q('a2', 'Citra Dewi', 'checked_in', no: 2),
    q('a3', 'Dedi Hasibuan', 'checked_in', no: 3),
    q('a4', 'Eka Nasution', 'confirmed', hour: 5),
  ]
  ..complaints['a1'] = 'Demam tiga hari dan batuk'
  ..health['a1'] = HealthProfile(birthDate: DateTime.utc(1990, 5, 17), gender: 'P', allergies: 'Penisilin');

MedicalRecord rec(
  String id,
  String name, {
  DateTime? at,
  List<Addendum> addenda = const [],
  List<PrescriptionLine>? rx,
}) => MedicalRecord(
  id: id,
  appointmentId: 'ap$id',
  patientName: name,
  doctorName: 'dr. Andalas',
  clinicName: 'Klinik Uji',
  subjective: 'Batuk berdahak',
  objective: 'Suhu 38',
  assessment: 'ISPA rahasia-diagnosis',
  plan: 'Istirahat',
  prescriptions: rx ?? const [PrescriptionLine(name: 'Parasetamol', dose: '3 x 1', instructions: 'Sesudah makan')],
  patientNote: 'Kontrol bila perlu',
  createdAt: at ?? DateTime.utc(2026, 12, 11, 1),
  addenda: addenda,
);

class H {
  final GoRouter router;
  final FakeDoctorRepository repo;
  final FakeAuthRepository auth;
  final List<({Uint8List bytes, String filename})> shared;
  H(this.router, this.repo, this.auth, this.shared);
}

Future<H> pumpDoctor(
  WidgetTester tester, {
  String initial = '/dokter',
  FakeDoctorRepository? repo,
  Size size = const Size(800, 1800),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = FakeAuthRepository()..snapshot = doctorSnapshot();
  final r = repo ?? baseRepo();
  final session = Session(auth);
  final router = buildRouter(session, initialLocation: initial, clock: () => now0);
  addTearDown(router.dispose);
  addTearDown(session.dispose);
  final shared = <({Uint8List bytes, String filename})>[];
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<AuthRepository>.value(value: auth),
        Provider<DoctorRepository>.value(value: r),
        Provider<CatalogRepository>.value(value: FakeCatalogRepository()),
        ChangeNotifierProvider<BookingDraft>.value(value: BookingDraft(store: MemoryDraftStore())),
        Provider<PatientRepository>.value(value: FakePatientRepository()),
        Provider<PdfSharer>.value(value: (bytes, name) async => shared.add((bytes: bytes, filename: name))),
        ChangeNotifierProvider<Session>.value(value: session),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return H(router, r, auth, shared);
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(Key(key));
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Ketuk tombol yang menahan dialog atau permintaan (indikator putarnya tidak pernah "selesai").
Future<void> tapBusy(WidgetTester tester, String key) async {
  final f = find.byKey(Key(key));
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> enter(WidgetTester tester, String key, String text) async {
  final f = find.byKey(Key(key));
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pump();
}

String fieldText(WidgetTester tester, String key) => tester.widget<TextField>(find.byKey(Key(key))).controller!.text;

void main() {
  group('antrean', () {
    testWidgets('kartu pasien saat ini, antrean menunggu urut giliran, dan belum check-in', (tester) async {
      await pumpDoctor(tester);
      expect(find.byKey(const Key('current_card')), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const Key('current_card')), matching: find.text('Budi Santoso')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('waiting_a2')), findsOneWidget);
      expect(find.byKey(const Key('waiting_a3')), findsOneWidget);
      expect(find.text('Eka Nasution'), findsOneWidget);
      // Tidak ada tombol tandai tidak hadir untuk dokter (server hanya mengizinkan klinik).
      expect(find.textContaining('Tandai tidak hadir'), findsNothing);
      for (final l in ['Antrean', 'Arsip', 'Jadwal', 'Akun']) {
        expect(find.byTooltip(l), findsOneWidget);
      }
    });

    testWidgets('Panggil berikutnya terkunci selama ada pasien diperiksa', (tester) async {
      final h = await pumpDoctor(tester);
      final btn = tester.widget<FilledButton>(
        find.descendant(of: find.byKey(const Key('call_next')), matching: find.bySubtype<FilledButton>()),
      );
      expect(btn.onPressed, isNull);
      expect(h.repo.calls, isNot(contains('callNext')));
    });

    testWidgets('Panggil berikutnya memindahkan pasien pertama yang menunggu menjadi pasien saat ini', (tester) async {
      final repo = baseRepo()..queue[0] = q('a1', 'Budi Santoso', 'completed', no: 1, completedAt: now0);
      await pumpDoctor(tester, repo: repo);
      expect(find.byKey(const Key('current_card')), findsNothing);
      await tapKey(tester, 'call_next');
      expect(repo.calls.where((c) => c == 'callNext'), hasLength(1));
      expect(
        find.descendant(of: find.byKey(const Key('current_card')), matching: find.text('Citra Dewi')),
        findsOneWidget,
      );
    });

    testWidgets('server mengembalikan NULL: pesan tidak ada pasien menunggu, bukan galat', (tester) async {
      final repo = FakeDoctorRepository()..queue = [q('a4', 'Eka Nasution', 'confirmed', hour: 5)];
      await pumpDoctor(tester, repo: repo);
      await tapKey(tester, 'call_next');
      expect(find.text('Tidak ada pasien menunggu.'), findsOneWidget);
      expect(find.text(businessError('forbidden').message), findsNothing);
    });

    testWidgets('still_in_progress dari server ditampilkan dalam bahasa Indonesia', (tester) async {
      final repo = FakeDoctorRepository()..queue = [q('a2', 'Citra Dewi', 'checked_in', no: 2)];
      await pumpDoctor(tester, repo: repo);
      repo.failNext = businessError('still_in_progress');
      await tapKey(tester, 'call_next');
      expect(find.text('Masih ada pasien yang sedang diperiksa.'), findsOneWidget);
    });

    testWidgets('Lewati meminta konfirmasi lalu memindahkan pasien ke akhir antrean', (tester) async {
      final repo = baseRepo();
      await pumpDoctor(tester, repo: repo);
      await tapKey(tester, 'skip_current');
      expect(find.byKey(const Key('skip_confirm')), findsOneWidget);
      expect(repo.calls.where((c) => c.startsWith('skip')), isEmpty);
      await tapKey(tester, 'skip_confirm');
      expect(repo.calls, contains('skip:a1'));
      expect(find.byKey(const Key('current_card')), findsNothing);
      expect(find.byKey(const Key('waiting_a1')), findsOneWidget);
      // Nomor tetap 1 tetapi sekarang paling belakang: a2 dan a3 lebih dulu.
      final order = [
        'waiting_a2',
        'waiting_a3',
        'waiting_a1',
      ].map((k) => tester.getTopLeft(find.byKey(Key(k))).dy).toList();
      expect(order, [...order]..sort());
    });

    testWidgets('dokter belum aktif: keadaan jelas, tanpa data pasien, arsip tetap bisa dibuka', (tester) async {
      final repo = baseRepo()
        ..profile = const DoctorProfile(
          id: 'd1',
          name: 'dr. Andalas',
          status: DoctorStatus.pending,
          clinicApproved: true,
        );
      final h = await pumpDoctor(tester, repo: repo);
      expect(find.byKey(const Key('doctor_inactive')), findsOneWidget);
      expect(find.textContaining('menunggu verifikasi ulang'), findsWidgets);
      expect(find.text('Budi Santoso'), findsNothing);
      expect(find.byKey(const Key('call_next')), findsNothing);
      await tapKey(tester, 'open_archive_inactive');
      expect(loc(h.router), '/dokter/arsip');
    });

    testWidgets('klinik tidak aktif juga menutup antrean', (tester) async {
      final repo = baseRepo()
        ..profile = const DoctorProfile(
          id: 'd1',
          name: 'dr. Andalas',
          status: DoctorStatus.approved,
          clinicApproved: false,
        );
      await pumpDoctor(tester, repo: repo);
      expect(find.byKey(const Key('doctor_inactive')), findsOneWidget);
      expect(find.text('Citra Dewi'), findsNothing);
    });
  });

  group('pasien', () {
    testWidgets('umur dari tanggal lahir, jenis kelamin, alergi disorot, keluhan', (tester) async {
      await pumpDoctor(tester, initial: '/dokter/pasien/a1');
      expect(find.text('Budi Santoso'), findsOneWidget);
      expect(find.byKey(const Key('patient_age')), findsOneWidget);
      expect(find.textContaining('36 tahun'), findsOneWidget);
      expect(find.textContaining('Perempuan'), findsOneWidget);
      expect(find.byKey(const Key('patient_allergies')), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const Key('patient_allergies')), matching: find.text('Penisilin')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('patient_allergies')),
          matching: find.byIcon(Icons.warning_amber_rounded),
        ),
        findsOneWidget,
      );
      expect(find.text('Demam tiga hari dan batuk'), findsOneWidget);
    });

    testWidgets('jendela tertutup: tidak menampilkan apa pun dari data pasien', (tester) async {
      final repo = baseRepo()
        ..queue = [q('a9', 'Fani Lama', 'completed', no: 9, completedAt: now0.subtract(const Duration(hours: 30)))]
        ..complaints['a9'] = 'KELUHAN-LAMA'
        ..health['a9'] = const HealthProfile(allergies: 'ALERGI-LAMA');
      await pumpDoctor(tester, initial: '/dokter/pasien/a9', repo: repo);
      expect(find.byKey(const Key('patient_window_closed')), findsOneWidget);
      expect(find.text('KELUHAN-LAMA'), findsNothing);
      expect(find.text('ALERGI-LAMA'), findsNothing);
    });

    testWidgets('profil kesehatan kosong ditulis belum diisi, bukan kosong diam-diam', (tester) async {
      final repo = baseRepo()..health.clear();
      await pumpDoctor(tester, initial: '/dokter/pasien/a1', repo: repo);
      expect(find.text('Pasien belum mengisi profil kesehatan.'), findsOneWidget);
    });
  });

  group('formulir rekam medis', () {
    testWidgets('kirim tanpa diagnosis menampilkan galat di kolomnya dan tidak memanggil server', (tester) async {
      final repo = baseRepo();
      await pumpDoctor(tester, initial: '/dokter/rekam/a1', repo: repo);
      await enter(tester, 'f_subjective', 'Batuk');
      await tapKey(tester, 'submit_record');
      expect(find.text('Diagnosis wajib diisi.'), findsOneWidget);
      expect(find.byKey(const Key('confirm_submit')), findsNothing);
      expect(repo.calls.where((c) => c.startsWith('submit')), isEmpty);
    });

    testWidgets('kirim meminta konfirmasi bahwa isi tidak bisa diubah; Periksa lagi tidak mengirim', (tester) async {
      final repo = baseRepo();
      await pumpDoctor(tester, initial: '/dokter/rekam/a1', repo: repo);
      await enter(tester, 'f_assessment', 'ISPA');
      await tapBusy(tester, 'submit_record');
      expect(find.textContaining('tidak bisa diubah'), findsOneWidget);
      expect(find.textContaining('catatan tambahan'), findsOneWidget);
      await tapKey(tester, 'cancel_submit');
      expect(repo.calls.where((c) => c.startsWith('submit')), isEmpty);
    });

    testWidgets('konfirmasi mengirim tepat sekali dengan muatan benar lalu kembali ke antrean', (tester) async {
      final repo = baseRepo();
      final h = await pumpDoctor(tester, initial: '/dokter/rekam/a1', repo: repo);
      await enter(tester, 'f_subjective', ' Batuk ');
      await enter(tester, 'f_assessment', 'ISPA');
      await tapKey(tester, 'rx_add');
      await enter(tester, 'rx_name_0', 'Parasetamol');
      await enter(tester, 'rx_dose_0', '3 x 1');
      await tapBusy(tester, 'submit_record');
      await tapKey(tester, 'confirm_submit');
      expect(repo.calls.where((c) => c == 'submit:a1'), hasLength(1));
      expect(repo.payloads.single, {
        'subjective': 'Batuk',
        'assessment': 'ISPA',
        'prescriptions': [
          {'name': 'Parasetamol', 'dose': '3 x 1'},
        ],
      });
      expect(loc(h.router), '/dokter');
      expect(find.byKey(const Key('current_card')), findsNothing, reason: 'janji sudah selesai');
    });

    testWidgets('gagal kirim mempertahankan semua isian dan menampilkan pesan', (tester) async {
      final repo = baseRepo();
      final h = await pumpDoctor(tester, initial: '/dokter/rekam/a1', repo: repo);
      await enter(tester, 'f_subjective', 'Batuk berdahak');
      await enter(tester, 'f_assessment', 'ISPA');
      await tapKey(tester, 'rx_add');
      await enter(tester, 'rx_name_0', 'Parasetamol');
      repo.failNext = const AppException('offline', 'Tidak ada koneksi internet.');
      await tapBusy(tester, 'submit_record');
      await tapKey(tester, 'confirm_submit');
      expect(find.text('Tidak ada koneksi internet.'), findsOneWidget);
      expect(loc(h.router), '/dokter/rekam/a1');
      expect(fieldText(tester, 'f_subjective'), 'Batuk berdahak');
      expect(fieldText(tester, 'f_assessment'), 'ISPA');
      expect(fieldText(tester, 'rx_name_0'), 'Parasetamol');
      // Percobaan ulang berhasil.
      await tapBusy(tester, 'submit_record');
      await tapKey(tester, 'confirm_submit');
      expect(loc(h.router), '/dokter');
    });

    testWidgets('already_completed dari server tampil sebagai pesan Indonesia dan isian tetap', (tester) async {
      final repo = baseRepo();
      await pumpDoctor(tester, initial: '/dokter/rekam/a1', repo: repo);
      await enter(tester, 'f_assessment', 'ISPA');
      repo.failNext = businessError('already_completed');
      await tapBusy(tester, 'submit_record');
      await tapKey(tester, 'confirm_submit');
      expect(find.text('Rekam medis untuk kunjungan ini sudah dikirim.'), findsOneWidget);
      expect(fieldText(tester, 'f_assessment'), 'ISPA');
    });

    testWidgets('kembali dengan isian belum terkirim meminta konfirmasi; Tetap di sini mempertahankan isian', (
      tester,
    ) async {
      await pumpDoctor(tester, initial: '/dokter');
      await tapKey(tester, 'open_record_current');
      expect(find.byKey(const Key('f_plan')), findsOneWidget);
      await enter(tester, 'f_plan', 'Istirahat');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('leave_confirm')), findsOneWidget);
      await tapKey(tester, 'leave_stay');
      expect(find.byKey(const Key('f_plan')), findsOneWidget);
      expect(fieldText(tester, 'f_plan'), 'Istirahat');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapKey(tester, 'leave_confirm');
      expect(find.byKey(const Key('f_plan')), findsNothing);
      expect(find.byKey(const Key('call_next')), findsOneWidget);
    });

    testWidgets('kembali tanpa isian langsung keluar tanpa konfirmasi', (tester) async {
      await pumpDoctor(tester, initial: '/dokter');
      await tapKey(tester, 'open_record_current');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('leave_confirm')), findsNothing);
      expect(find.byKey(const Key('f_plan')), findsNothing);
      expect(find.byKey(const Key('call_next')), findsOneWidget);
    });

    testWidgets('sisa karakter dihitung dan batas diberlakukan; resep bisa ditambah dan dihapus', (tester) async {
      await pumpDoctor(tester, initial: '/dokter/rekam/a1');
      expect(find.text('Sisa 4000 karakter'), findsWidgets);
      await enter(tester, 'f_assessment', 'abc');
      expect(tester.widget<Text>(find.byKey(const Key('f_assessment_left'))).data, 'Sisa 3997 karakter');
      await enter(tester, 'f_plan', 'x' * 4100);
      expect(fieldText(tester, 'f_plan').length, 4000);
      expect(tester.widget<Text>(find.byKey(const Key('f_plan_left'))).data, 'Sisa 0 karakter');

      await tapKey(tester, 'rx_add');
      await tapKey(tester, 'rx_add');
      expect(find.byKey(const Key('rx_name_1')), findsOneWidget);
      await enter(tester, 'rx_name_0', 'Obat A');
      await enter(tester, 'rx_name_1', 'Obat B');
      await tapKey(tester, 'rx_remove_0');
      expect(find.byKey(const Key('rx_name_1')), findsNothing);
      expect(fieldText(tester, 'rx_name_0'), 'Obat B');
      final list = tester.state<ScrollableState>(find.byType(Scrollable).first);
      for (var i = 0; i < 40; i++) {
        list.position.jumpTo(list.position.maxScrollExtent);
        await tester.pump();
        final add = find.byKey(const Key('rx_add'));
        if (tester.widget<OutlinedButton>(add).onPressed == null) break;
        await tester.tap(add);
        await tester.pumpAndSettle();
      }
      list.position.jumpTo(list.position.maxScrollExtent);
      await tester.pump();
      expect(find.byKey(const Key('rx_name_29')), findsOneWidget);
      expect(find.byKey(const Key('rx_name_30')), findsNothing);
    });

    testWidgets('baris resep berisi dosis tanpa nama menampilkan galat pada kolom nama', (tester) async {
      final repo = baseRepo();
      await pumpDoctor(tester, initial: '/dokter/rekam/a1', repo: repo);
      await enter(tester, 'f_assessment', 'ISPA');
      await tapKey(tester, 'rx_add');
      await enter(tester, 'rx_dose_0', '3 x 1');
      await tapKey(tester, 'submit_record');
      expect(find.text('Nama obat wajib diisi.'), findsOneWidget);
      expect(repo.calls.where((c) => c.startsWith('submit')), isEmpty);
    });

    testWidgets('isian rekam medis tidak ditulis ke penyimpanan perangkat', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final repo = baseRepo();
      await pumpDoctor(tester, initial: '/dokter/rekam/a1', repo: repo);
      await enter(tester, 'f_subjective', 'RAHASIA-SUBJEKTIF');
      await enter(tester, 'f_assessment', 'RAHASIA-DIAGNOSIS');
      await tapKey(tester, 'rx_add');
      await enter(tester, 'rx_name_0', 'RAHASIA-OBAT');
      await tapBusy(tester, 'submit_record');
      await tapKey(tester, 'cancel_submit');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), isEmpty);
    });

    test('kode layar dokter tidak memakai penyimpanan perangkat atau log', () {
      final files = [
        File('lib/data/doctor_repository.dart'),
        ...Directory('lib/features/doctor').listSync().whereType<File>(),
      ];
      expect(files.length, greaterThan(5));
      for (final f in files) {
        final src = f.readAsStringSync();
        expect(src, isNot(contains('shared_preferences')), reason: f.path);
        expect(src, isNot(contains('dart:io')), reason: f.path);
        expect(src, isNot(contains('path_provider')), reason: f.path);
        expect(RegExp(r'\b(print|debugPrint|log)\(').hasMatch(src), isFalse, reason: f.path);
      }
    });
  });

  group('arsip', () {
    FakeDoctorRepository archiveRepo() => baseRepo()
      ..records = [
        rec('r1', 'Budi Santoso', at: DateTime.utc(2026, 12, 11, 1)),
        rec('r2', 'Citra Dewi', at: DateTime.utc(2026, 12, 10, 4)),
      ];

    testWidgets('daftar rekam medis saya, cari nama pasien, dan filter tanggal', (tester) async {
      final repo = archiveRepo();
      await pumpDoctor(tester, initial: '/dokter/arsip', repo: repo);
      expect(find.byKey(const Key('record_r1')), findsOneWidget);
      expect(find.byKey(const Key('record_r2')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('archive_search')), 'citra');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('myRecords:citra:'));
      expect(find.byKey(const Key('record_r1')), findsNothing);
      expect(find.byKey(const Key('record_r2')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('archive_search')), '');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('record_r1')), findsOneWidget);

      await tapKey(tester, 'archive_date');
      await tester.tap(find.text('10'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(repo.calls.any((c) => c.endsWith(':2026-12-10')), isTrue);
      expect(find.byKey(const Key('record_r1')), findsNothing);
      expect(find.byKey(const Key('record_r2')), findsOneWidget);
      await tapKey(tester, 'archive_date_clear');
      expect(find.byKey(const Key('record_r1')), findsOneWidget);
    });

    testWidgets('dokter nonaktif tetap bisa membuka arsipnya', (tester) async {
      final repo = archiveRepo()
        ..profile = const DoctorProfile(
          id: 'd1',
          name: 'dr. Andalas',
          status: DoctorStatus.inactive,
          clinicApproved: false,
        );
      await pumpDoctor(tester, initial: '/dokter/arsip', repo: repo);
      expect(find.byKey(const Key('record_r1')), findsOneWidget);
    });

    testWidgets('detail hanya menawarkan Tambah catatan, tidak ada ubah atau hapus', (tester) async {
      await pumpDoctor(tester, initial: '/dokter/arsip/r1', repo: archiveRepo());
      expect(find.text('ISPA rahasia-diagnosis'), findsOneWidget);
      expect(find.byKey(const Key('add_addendum')), findsOneWidget);
      expect(find.text('Tambah catatan'), findsWidgets);
      expect(find.byIcon(Icons.edit), findsNothing);
      expect(find.byIcon(Icons.delete), findsNothing);
      expect(find.textContaining('Ubah'), findsNothing);
      expect(find.textContaining('Edit'), findsNothing);
      expect(find.textContaining('Hapus'), findsNothing);
    });

    testWidgets('tambah catatan menambah catatan tanpa mengubah isi rekam medis', (tester) async {
      final repo = archiveRepo();
      await pumpDoctor(tester, initial: '/dokter/arsip/r1', repo: repo);
      await tapKey(tester, 'add_addendum');
      await enter(tester, 'addendum_field', 'Hasil lab susulan normal');
      await tapKey(tester, 'addendum_send');
      expect(repo.calls, contains('addendum:r1'));
      expect(find.text('Hasil lab susulan normal'), findsOneWidget);
      expect(find.text('ISPA rahasia-diagnosis'), findsOneWidget);
      expect(repo.records.first.assessment, 'ISPA rahasia-diagnosis');
    });

    testWidgets('catatan kosong ditolak di kolomnya; batas 20 catatan ditampilkan dalam bahasa Indonesia', (
      tester,
    ) async {
      final repo = archiveRepo();
      await pumpDoctor(tester, initial: '/dokter/arsip/r1', repo: repo);
      await tapKey(tester, 'add_addendum');
      await tapKey(tester, 'addendum_send');
      expect(find.text('Catatan tidak boleh kosong.'), findsOneWidget);
      expect(repo.calls.where((c) => c.startsWith('addendum')), isEmpty);
      repo.failNext = businessError('addendum_limit');
      await enter(tester, 'addendum_field', 'Satu lagi');
      await tapKey(tester, 'addendum_send');
      expect(find.text('Catatan tambahan untuk rekam medis ini sudah mencapai batas 20.'), findsOneWidget);
      expect(fieldText(tester, 'addendum_field'), 'Satu lagi');
    });

    testWidgets('dokter nonaktif membaca arsip tetapi tidak bisa menambah catatan', (tester) async {
      final repo = archiveRepo()
        ..profile = const DoctorProfile(
          id: 'd1',
          name: 'dr. Andalas',
          status: DoctorStatus.inactive,
          clinicApproved: true,
        );
      await pumpDoctor(tester, initial: '/dokter/arsip/r1', repo: repo);
      expect(find.text('ISPA rahasia-diagnosis'), findsOneWidget);
      expect(find.byKey(const Key('add_addendum')), findsNothing);
      expect(find.byKey(const Key('addendum_blocked')), findsOneWidget);
    });

    testWidgets('resep bisa dicetak atau dibagikan tanpa diagnosis', (tester) async {
      final h = await pumpDoctor(tester, initial: '/dokter/arsip/r1', repo: archiveRepo());
      await tapKey(tester, 'record_pdf');
      expect(h.shared, hasLength(1));
      expect(h.shared.single.filename, 'resep-2026-12-11.pdf');
      expect(h.shared.single.bytes.length, greaterThan(100));
      expect(find.text('PDF resep tidak memuat diagnosis.'), findsOneWidget);
    });
  });

  group('jadwal dan akun', () {
    testWidgets('jadwal hanya baca: sesi per hari dan cuti', (tester) async {
      final repo = baseRepo()
        ..scheduleData = DoctorSchedule(
          sessions: {
            1: [const TimeRange('08:00', '12:00'), const TimeRange('15:00', '18:00')],
            3: [const TimeRange('09:00', '11:00')],
          },
          timeOff: [
            TimeOffEntry(
              id: 't1',
              doctorId: 'd1',
              from: DateTime.utc(2026, 12, 24),
              to: DateTime.utc(2026, 12, 26),
              note: 'Natal',
            ),
          ],
        );
      await pumpDoctor(tester, initial: '/dokter/jadwal', repo: repo);
      expect(find.byKey(const Key('schedule_day_1')), findsOneWidget);
      expect(find.textContaining('08.00–12.00'), findsOneWidget);
      expect(find.textContaining('15.00–18.00'), findsOneWidget);
      expect(find.textContaining('24 Desember 2026'), findsOneWidget);
      expect(find.textContaining('Natal'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.byIcon(Icons.edit), findsNothing);
    });

    testWidgets('akun menampilkan nama, status, dan tombol keluar', (tester) async {
      final h = await pumpDoctor(tester, initial: '/dokter/akun');
      expect(find.text('dr. Andalas'), findsOneWidget);
      expect(find.byKey(const Key('doctor_status')), findsOneWidget);
      h.auth.snapshot = const AuthSnapshot.guest();
      await tapKey(tester, 'doctor_sign_out');
      expect(h.auth.calls, contains('signOut'));
    });

    testWidgets('tab Akun pasien memberi pintu ke ruang kerja dokter', (tester) async {
      final h = await pumpDoctor(tester, initial: '/akun');
      await tapKey(tester, 'doctor_workspace');
      expect(loc(h.router), '/dokter');
      expect(find.byKey(const Key('call_next')), findsOneWidget);
    });

    testWidgets('gerbang: pengguna biasa dialihkan dari /dokter', (tester) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final auth = FakeAuthRepository()..snapshot = fakeSnapshot();
      final session = Session(auth);
      final router = buildRouter(session, initialLocation: '/dokter', clock: () => now0);
      addTearDown(router.dispose);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<AuthRepository>.value(value: auth),
            Provider<DoctorRepository>.value(value: baseRepo()),
            Provider<CatalogRepository>.value(value: FakeCatalogRepository()),
            ChangeNotifierProvider<BookingDraft>.value(value: BookingDraft(store: MemoryDraftStore())),
            Provider<PatientRepository>.value(value: FakePatientRepository()),
            ChangeNotifierProvider<Session>.value(value: session),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      expect(loc(router), isNot(startsWith('/dokter')));
    });
  });

  group('galat dalam bahasa Indonesia', () {
    test('kode yang bisa muncul dari layar dokter punya pesan Indonesia', () {
      const expected = {
        'assessment_required': 'Diagnosis wajib diisi.',
        'invalid_payload': 'Isian tidak valid.',
        'already_completed': 'Rekam medis untuk kunjungan ini sudah dikirim.',
        'invalid_transition': 'Tindakan ini tidak bisa dilakukan pada status sekarang.',
        'not_found': 'Data tidak ditemukan.',
        'still_in_progress': 'Masih ada pasien yang sedang diperiksa.',
        'addendum_limit': 'Catatan tambahan untuk rekam medis ini sudah mencapai batas 20.',
      };
      expected.forEach((code, msg) => expect(businessError(code).message, msg, reason: code));
      expect(businessError('forbidden').message, contains('izin'));
    });
  });

  group('tata letak 360px, teks 2.0', () {
    const narrow = Size(360, 740);
    void noOverflow(WidgetTester tester) => expect(tester.takeException(), isNull);
    Future<void> scrollTo(WidgetTester tester, String key) async {
      try {
        await tester.scrollUntilVisible(find.byKey(Key(key)), 200, scrollable: find.byType(Scrollable).first);
        await tester
            .pump(); // ensureVisible memindahkan gulir tanpa menata ulang; tata ulang sebelum kontrol berikutnya
      } catch (e) {
        fail('tidak bisa menggulir ke $key: $e');
      }
    }

    FakeDoctorRepository longRepo() => baseRepo()
      ..queue = [
        q('a1', 'Nama Pasien Yang Sangat Panjang Sekali Untuk Menguji Tata Letak Layar', 'in_progress', no: 1),
        q('a2', 'Citra Dewi', 'checked_in', no: 2),
        q('a4', 'Eka Nasution', 'confirmed', hour: 5),
      ]
      ..records = [rec('r1', 'Nama Pasien Yang Sangat Panjang Sekali Untuk Menguji Tata Letak Layar')];

    testWidgets('antrean', (tester) async {
      await pumpDoctor(tester, repo: longRepo(), size: narrow, textScale: 2.0);
      for (final k in [
        'current_card',
        'open_record_current',
        'open_patient_current',
        'skip_current',
        'call_next',
        'waiting_a2',
      ]) {
        await scrollTo(tester, k);
      }
      noOverflow(tester);
    });

    testWidgets('pasien', (tester) async {
      final repo = longRepo()
        ..health['a1'] = const HealthProfile(allergies: 'Penisilin dan sulfa dan banyak lagi alergi lain');
      repo.complaints['a1'] = 'Keluhan';
      await pumpDoctor(tester, initial: '/dokter/pasien/a1', repo: repo, size: narrow, textScale: 2.0);
      for (final k in ['patient_allergies', 'patient_complaint', 'patient_open_record']) {
        await scrollTo(tester, k);
      }
      noOverflow(tester);
    });

    testWidgets('formulir rekam medis', (tester) async {
      await pumpDoctor(tester, initial: '/dokter/rekam/a1', repo: longRepo(), size: narrow, textScale: 2.0);
      for (final k in ['f_subjective', 'f_objective', 'f_assessment', 'f_plan', 'rx_add']) {
        await scrollTo(tester, k);
      }
      await tester.tap(find.byKey(const Key('rx_add')));
      await tester.pumpAndSettle();
      for (final k in ['rx_name_0', 'rx_dose_0', 'rx_instr_0', 'rx_remove_0', 'f_patient_note', 'submit_record']) {
        await scrollTo(tester, k);
      }
      noOverflow(tester);
    });

    testWidgets('arsip dan detail', (tester) async {
      await pumpDoctor(tester, initial: '/dokter/arsip', repo: longRepo(), size: narrow, textScale: 2.0);
      for (final k in ['archive_search', 'archive_date', 'record_r1']) {
        await scrollTo(tester, k);
      }
      noOverflow(tester);
      await pumpDoctor(tester, initial: '/dokter/arsip/r1', repo: longRepo(), size: narrow, textScale: 2.0);
      for (final k in ['record_pdf', 'add_addendum']) {
        await scrollTo(tester, k);
      }
      noOverflow(tester);
    });

    testWidgets('jadwal dan akun', (tester) async {
      await pumpDoctor(tester, initial: '/dokter/jadwal', size: narrow, textScale: 2.0);
      noOverflow(tester);
      await pumpDoctor(tester, initial: '/dokter/akun', size: narrow, textScale: 2.0);
      await scrollTo(tester, 'doctor_sign_out');
      noOverflow(tester);
    });
  });
}
