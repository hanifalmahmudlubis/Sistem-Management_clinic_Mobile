import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:klinikku/core/links.dart';
import 'package:klinikku/data/admin_repository.dart';
import 'package:klinikku/data/auth_repository.dart';
import 'package:klinikku/data/catalog_repository.dart';
import 'package:klinikku/data/patient_repository.dart';
import 'package:klinikku/core/prescription_pdf.dart';
import 'package:klinikku/state/booking_draft.dart';
import 'package:klinikku/data/clinic_repository.dart';
import 'package:klinikku/models/account.dart';
import 'package:klinikku/models/admin.dart';
import 'package:klinikku/models/partner.dart';
import 'package:klinikku/router.dart';
import 'package:klinikku/state/session.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../fakes/fake_admin_repository.dart';
import '../fakes/fake_auth_repository.dart';
import '../fakes/fake_catalog_repository.dart';
import '../fakes/fake_patient_repository.dart';
import '../fakes/fake_clinic_repository.dart';

/// Lokasi teratas, termasuk layar yang dibuka dengan push.
String loc(GoRouter r) => r.routerDelegate.currentConfiguration.uri.toString();

AuthSnapshot adminSnapshot() =>
    fakeSnapshot(methods: const {'password', 'totp'}, aal2: true, totpFactorId: 'f1', role: Role.admin, consent: false);

class H {
  final GoRouter router;
  final FakeAdminRepository admin;
  final List<Uri> opened;
  H(this.router, this.admin, this.opened);
}

Future<H> pumpAdmin(
  WidgetTester tester, {
  String initial = '/admin',
  FakeAdminRepository? admin,
  AuthSnapshot? snapshot,
  Size size = const Size(800, 2400),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = FakeAuthRepository()..snapshot = snapshot ?? adminSnapshot();
  final repo = admin ?? FakeAdminRepository();
  final session = Session(auth);
  final router = buildRouter(session, initialLocation: initial);
  addTearDown(router.dispose);
  addTearDown(session.dispose);
  final opened = <Uri>[];
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<AuthRepository>.value(value: auth),
        Provider<CatalogRepository>.value(value: FakeCatalogRepository()),
        Provider<PatientRepository>.value(value: FakePatientRepository()),
        ChangeNotifierProvider<BookingDraft>.value(value: BookingDraft(store: MemoryDraftStore())),
        Provider<PdfSharer>.value(value: (bytes, name) async {}),
        Provider<ClinicRepository>.value(value: FakeClinicRepository()),
        Provider<AdminRepository>.value(value: repo),
        Provider<UrlOpener>.value(
          value: (u) async {
            opened.add(u);
            return true;
          },
        ),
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
  return H(router, repo, opened);
}

Future<void> enter(WidgetTester tester, String key, String text) async {
  final f = find.byKey(Key(key));
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pump();
}

Future<void> tapKey(WidgetTester tester, String key) async {
  // Daftar malas: gulir dulu bila tombolnya belum dibangun (layar sempit, teks besar).
  if (find.byKey(Key(key)).evaluate().isEmpty) {
    await tester.scrollUntilVisible(find.byKey(Key(key)), 300, scrollable: find.byType(Scrollable).first);
  }
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

bool enabled(WidgetTester tester, String key) {
  final b = tester.widget<FilledButton>(
    find.descendant(of: find.byKey(Key(key)), matching: find.byWidgetPredicate((w) => w is FilledButton), matchRoot: true),
  );
  return b.onPressed != null;
}

void main() {
  testWidgets('catatan admin: Simpan mati untuk catatan pendek, lalu terkirim untuk klinik itu', (tester) async {
    final h = await pumpAdmin(tester, initial: '/admin/klinik/c1');
    await tapKey(tester, 'add_note');
    await enter(tester, 'note_text', 'abc');
    expect(tester.widget<FilledButton>(find.byKey(const Key('save_note'))).onPressed, isNull);
    await enter(tester, 'note_text', 'Nomor dikonfirmasi lewat telepon');
    await tapKey(tester, 'save_note');
    expect(h.admin.decisions.single, {
      'call': 'addNote',
      'target': 'clinic',
      'id': 'c1',
      'note': 'Nomor dikonfirmasi lewat telepon',
    });
  });

  group('pemeriksaan klinik: Setujui', () {
    testWidgets('mati sampai empat centang dan sumber nomor telepon (>= 8 karakter) terisi', (tester) async {
      final h = await pumpAdmin(tester, initial: '/admin/klinik/c1');
      expect(enabled(tester, 'approve'), isFalse);

      for (final k in ['check_license', 'check_nib', 'check_sip']) {
        await tapKey(tester, k);
      }
      await enter(tester, 'phone_source', 'Daftar fasilitas resmi Kemenkes');
      // Baru tiga centang.
      expect(enabled(tester, 'approve'), isFalse);

      await tapKey(tester, 'check_phone');
      expect(enabled(tester, 'approve'), isTrue);

      // Sumber terlalu pendek mematikannya lagi.
      await enter(tester, 'phone_source', 'abc');
      expect(enabled(tester, 'approve'), isFalse);
      await enter(tester, 'phone_source', 'Google Maps');
      expect(enabled(tester, 'approve'), isTrue);

      await tapKey(tester, 'approve');
      expect(h.admin.decisions, hasLength(1));
      expect(h.admin.decisions.single, containsPair('call', 'decideClinic'));
      expect(h.admin.decisions.single, containsPair('decision', 'approved'));
      expect(h.admin.decisions.single['checks'], {
        'license_ok': true,
        'nib_ok': true,
        'sip_ok': true,
        'phone_ok': true,
        'phone_source': 'Google Maps',
      });
      // Berhasil: kembali dari layar pemeriksaan.
      expect(loc(h.router), isNot('/admin/klinik/c1'));
    });

    testWidgets('menjelaskan nomor harus dari sumber selain formulir dan menampilkan nomor formulir sebagai larangan', (
      tester,
    ) async {
      await pumpAdmin(tester, initial: '/admin/klinik/c1');
      expect(find.textContaining('selain formulir'), findsWidgets);
      expect(find.textContaining('Google Maps'), findsWidgets);
      expect(find.textContaining('Jangan pakai nomor ini'), findsOneWidget);
      expect(find.textContaining('(dari formulir): 0611234567, 081200000001'), findsOneWidget);
    });

    testWidgets('galat database ditampilkan dalam bahasa Indonesia dan layar tetap terbuka', (tester) async {
      // Muat berkas dulu, baru gagalkan tulisan.
      final h = await pumpAdmin(tester, initial: '/admin/klinik/c1');
      h.admin.failWith = const PostgrestException(message: 'checks_incomplete', code: 'P0001');
      for (final k in ['check_license', 'check_nib', 'check_sip', 'check_phone']) {
        await tapKey(tester, k);
      }
      await enter(tester, 'phone_source', 'Situs resmi klinik');
      await tapKey(tester, 'approve');
      expect(find.textContaining('Pemeriksaan belum lengkap'), findsOneWidget);
      expect(loc(h.router), '/admin/klinik/c1');
    });
  });

  group('pemeriksaan klinik: alasan', () {
    testWidgets('minta perbaikan dan tolak butuh alasan minimal 5 karakter', (tester) async {
      final h = await pumpAdmin(tester, initial: '/admin/klinik/c1');
      expect(enabled(tester, 'revise'), isFalse);
      expect(enabled(tester, 'reject'), isFalse);
      await enter(tester, 'reason', 'abcd');
      expect(enabled(tester, 'reject'), isFalse);
      await enter(tester, 'reason', 'Izin tidak cocok dengan OSS');
      expect(enabled(tester, 'revise'), isTrue);
      expect(enabled(tester, 'reject'), isTrue);

      await tapKey(tester, 'revise');
      expect(h.admin.decisions.single, containsPair('decision', 'needs_revision'));
      expect(h.admin.decisions.single, containsPair('reason', 'Izin tidak cocok dengan OSS'));
      expect(h.admin.decisions.single['checks'], isNull);
    });

    testWidgets('tolak mengirim keputusan rejected', (tester) async {
      final h = await pumpAdmin(tester, initial: '/admin/klinik/c1');
      await enter(tester, 'reason', 'Dokumen palsu');
      await tapKey(tester, 'reject');
      expect(h.admin.decisions.single, containsPair('decision', 'rejected'));
    });
  });

  group('bekukan dan aktifkan kembali', () {
    final approved = ClinicFile(
      clinic: OwnClinic(
        id: 'c2',
        status: ClinicStatus.approved,
        name: 'Klinik Mapan',
        phone: '0611111111',
        license: submittedClinic.license,
      ),
    );

    testWidgets('bekukan meminta alasan dan konfirmasi yang menyebut janji mendatang akan batal', (tester) async {
      final h = await pumpAdmin(tester, initial: '/admin/klinik/c2', admin: FakeAdminRepository()..file = approved);
      await tapKey(tester, 'suspend');

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.textContaining('janji mendatang'), findsOneWidget);
      expect(find.textContaining('dibatalkan'), findsOneWidget);
      expect(find.textContaining('disembunyikan'), findsOneWidget);

      // Tanpa alasan tidak bisa dikonfirmasi.
      expect(enabled(tester, 'confirm_suspend'), isFalse);
      await tester.enterText(find.byKey(const Key('suspend_reason')), 'abc');
      await tester.pump();
      expect(enabled(tester, 'confirm_suspend'), isFalse);
      await tester.enterText(find.byKey(const Key('suspend_reason')), 'Izin dicabut dinas');
      await tester.pump();
      expect(enabled(tester, 'confirm_suspend'), isTrue);
      expect(h.admin.decisions, isEmpty);

      await tester.tap(find.byKey(const Key('confirm_suspend')));
      await tester.pumpAndSettle();
      expect(h.admin.decisions.single, containsPair('call', 'suspend'));
      expect(h.admin.decisions.single, containsPair('reason', 'Izin dicabut dinas'));
    });

    testWidgets('Batal pada dialog tidak membekukan', (tester) async {
      final h = await pumpAdmin(tester, initial: '/admin/klinik/c2', admin: FakeAdminRepository()..file = approved);
      await tapKey(tester, 'suspend');
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(h.admin.decisions, isEmpty);
    });

    testWidgets('aktifkan kembali butuh alasan', (tester) async {
      final suspended = ClinicFile(
        clinic: OwnClinic(id: 'c3', status: ClinicStatus.suspended, name: 'Klinik Beku', statusReason: 'Izin habis'),
      );
      final h = await pumpAdmin(tester, initial: '/admin/klinik/c3', admin: FakeAdminRepository()..file = suspended);
      expect(enabled(tester, 'reactivate'), isFalse);
      await enter(tester, 'reason', 'Izin sudah diperpanjang');
      expect(enabled(tester, 'reactivate'), isTrue);
      await tapKey(tester, 'reactivate');
      expect(h.admin.decisions.single, containsPair('call', 'reactivate'));
      expect(h.admin.decisions.single, containsPair('reason', 'Izin sudah diperpanjang'));
    });
  });

  group('tautan pemeriksaan', () {
    testWidgets('membuka OSS dan pemeriksaan tenaga kesehatan lewat pembuka tautan yang disuntik', (tester) async {
      final h = await pumpAdmin(tester, initial: '/admin/klinik/c1');
      await tapKey(tester, 'open_oss');
      await tapKey(tester, 'open_sdmk');
      expect(h.opened, [Uri.parse('https://oss.go.id'), Uri.parse('https://satusehat.kemkes.go.id/sdmk')]);
    });
  });

  group('usulan perubahan', () {
    testWidgets('setujui langsung, tolak butuh alasan', (tester) async {
      final file = ClinicFile(
        clinic: OwnClinic(id: 'c2', status: ClinicStatus.approved, name: 'Klinik Mapan', license: submittedClinic.license),
        pendingChange: const ClinicChange(id: 'ch1', payload: {'name': 'Klinik Mapan Baru'}, status: 'pending'),
      );
      final h = await pumpAdmin(tester, initial: '/admin/klinik/c2', admin: FakeAdminRepository()..file = file);
      expect(find.textContaining('Klinik Mapan Baru'), findsOneWidget);

      expect(enabled(tester, 'reject_change'), isFalse);
      await enter(tester, 'change_reason', 'Alamat belum jelas');
      expect(enabled(tester, 'reject_change'), isTrue);
      await tapKey(tester, 'reject_change');
      expect(h.admin.decisions.single, containsPair('call', 'decideChange'));
      expect(h.admin.decisions.single, containsPair('approve', false));
    });

    testWidgets('setujui usulan', (tester) async {
      final file = ClinicFile(
        clinic: OwnClinic(id: 'c2', status: ClinicStatus.approved, name: 'Klinik Mapan', license: submittedClinic.license),
        pendingChange: const ClinicChange(id: 'ch1', payload: {'name': 'Klinik Mapan Baru'}, status: 'pending'),
      );
      final h = await pumpAdmin(tester, initial: '/admin/klinik/c2', admin: FakeAdminRepository()..file = file);
      await tapKey(tester, 'approve_change');
      expect(h.admin.decisions.single, containsPair('id', 'ch1'));
      expect(h.admin.decisions.single, containsPair('approve', true));
    });
  });

  group('pemeriksaan dokter', () {
    testWidgets('setujui, dan tolak butuh alasan minimal 5 karakter', (tester) async {
      final h = await pumpAdmin(tester, initial: '/admin/dokter/d1');
      expect(find.text('dr. Uji Dokter'), findsWidgets);
      expect(find.textContaining('UJI/SIP/D1'), findsOneWidget);
      expect(enabled(tester, 'reject_doctor'), isFalse);
      await enter(tester, 'reason', 'SIP tidak');
      expect(enabled(tester, 'reject_doctor'), isTrue);
      await enter(tester, 'reason', 'SIP');
      expect(enabled(tester, 'reject_doctor'), isFalse);
      await tapKey(tester, 'confirm_doctor_email');
      await tapKey(tester, 'approve_doctor');
      expect(h.admin.decisions.single, containsPair('call', 'decideDoctor'));
      expect(h.admin.decisions.single, containsPair('approve', true));
    });

    testWidgets('setujui butuh konfirmasi email dokter lewat telepon (hanya penjaga di layar)', (tester) async {
      final h = await pumpAdmin(tester, initial: '/admin/dokter/d1');
      expect(find.textContaining('Email yang akan disetujui'), findsOneWidget);
      expect(find.textContaining('Saya sudah menelepon dokter dan mengonfirmasi email dokter'), findsOneWidget);
      expect(enabled(tester, 'approve_doctor'), isFalse);
      await tapKey(tester, 'approve_doctor');
      expect(h.admin.decisions, isEmpty);
      await tapKey(tester, 'confirm_doctor_email');
      expect(enabled(tester, 'approve_doctor'), isTrue);
      await tapKey(tester, 'confirm_doctor_email');
      expect(enabled(tester, 'approve_doctor'), isFalse);
      await tapKey(tester, 'confirm_doctor_email');
      await tapKey(tester, 'approve_doctor');
      expect(h.admin.decisions.single, containsPair('approve', true));
    });

    testWidgets('tolak tidak butuh konfirmasi telepon', (tester) async {
      final h = await pumpAdmin(tester, initial: '/admin/dokter/d1');
      await enter(tester, 'reason', 'SIP tidak ditemukan');
      expect(enabled(tester, 'reject_doctor'), isTrue);
      await tapKey(tester, 'reject_doctor');
      expect(h.admin.decisions.single, containsPair('approve', false));
    });

    testWidgets('tolak mengirim alasan', (tester) async {
      final h = await pumpAdmin(tester, initial: '/admin/dokter/d1');
      await enter(tester, 'reason', 'SIP tidak ditemukan');
      await tapKey(tester, 'reject_doctor');
      expect(h.admin.decisions.single, containsPair('approve', false));
      expect(h.admin.decisions.single, containsPair('reason', 'SIP tidak ditemukan'));
    });
  });

  group('tab admin', () {
    testWidgets('Ringkasan menampilkan hitungan', (tester) async {
      await pumpAdmin(tester);
      expect(find.text('Menunggu pemeriksaan'), findsOneWidget);
      expect(find.text('Disetujui'), findsOneWidget);
      expect(find.text('Dibekukan'), findsOneWidget);
      expect(find.text('Laporan terbuka'), findsOneWidget);
      expect(find.byKey(const Key('count_waiting')), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const Key('count_waiting'))).data, '3');
      expect(tester.widget<Text>(find.byKey(const Key('count_approved'))).data, '5');
      expect(tester.widget<Text>(find.byKey(const Key('count_suspended'))).data, '1');
      expect(tester.widget<Text>(find.byKey(const Key('count_reports'))).data, '0');
    });

    testWidgets('navigasi bawah memuat Antrean, Klinik, dan Log', (tester) async {
      final h = await pumpAdmin(tester);
      for (final label in ['Ringkasan', 'Antrean', 'Klinik', 'Laporan', 'Log']) {
        expect(find.byTooltip(label), findsOneWidget);
      }
      await tester.tap(find.byTooltip('Antrean'));
      await tester.pumpAndSettle();
      expect(loc(h.router), '/admin/antrean');
      await tester.tap(find.byTooltip('Klinik'));
      await tester.pumpAndSettle();
      expect(loc(h.router), '/admin/klinik');
      await tester.tap(find.byTooltip('Log'));
      await tester.pumpAndSettle();
      expect(loc(h.router), '/admin/log');
    });

    testWidgets('Antrean menampilkan klinik, usulan, dan dokter; ketuk membuka pemeriksaan', (tester) async {
      final h = await pumpAdmin(tester, initial: '/admin/antrean');
      expect(find.text('Klinik Uji Sejahtera'), findsOneWidget);
      expect(find.textContaining('Usulan perubahan'), findsWidgets);
      expect(find.text('dr. Uji Dokter'), findsOneWidget);
      await tester.tap(find.text('dr. Uji Dokter'));
      await tester.pumpAndSettle();
      // Dibuka dengan push di atas panel: layar pemeriksaan dokter tampil dan berkasnya dimuat.
      expect(find.text('Pemeriksaan dokter'), findsOneWidget);
      expect(h.admin.calls, contains('doctorFile:d1'));
    });

    testWidgets('Antrean kosong dan gagal punya tampilan sendiri', (tester) async {
      final empty = FakeAdminRepository()..queue = const AdminQueue();
      await pumpAdmin(tester, initial: '/admin/antrean', admin: empty);
      expect(find.text('Antrean kosong'), findsOneWidget);
    });

    testWidgets('Antrean gagal memuat menampilkan Coba lagi', (tester) async {
      final failing = FakeAdminRepository()..failWith = const PostgrestException(message: 'x', code: 'XX000');
      final h = await pumpAdmin(tester, initial: '/admin/antrean', admin: failing);
      expect(find.text('Gagal memuat'), findsOneWidget);
      failing.failWith = null;
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Klinik Uji Sejahtera'), findsOneWidget);
      expect(h.admin.calls.where((c) => c == 'pending'), hasLength(2));
    });

    testWidgets('Klinik dapat disaring menurut status', (tester) async {
      final h = await pumpAdmin(tester, initial: '/admin/klinik');
      expect(find.text('Klinik Mapan'), findsOneWidget);
      expect(find.text('Klinik Beku'), findsOneWidget);
      await tester.tap(find.byKey(const Key('filter_suspended')));
      await tester.pumpAndSettle();
      expect(find.text('Klinik Mapan'), findsNothing);
      expect(find.text('Klinik Beku'), findsOneWidget);
      expect(h.admin.calls, contains('clinics:suspended'));
    });

    testWidgets('Log hanya baca dan memuat halaman berikutnya', (tester) async {
      final admin = FakeAdminRepository()
        ..log = [
          for (var i = 0; i < auditPageSize + 5; i++)
            AuditEntry(
              id: 1000 - i,
              action: 'clinic_approved',
              target: 'clinic',
              reason: 'alasan $i',
              createdAt: DateTime.utc(2026, 12, 10, 3, 0),
            ),
        ];
      final h = await pumpAdmin(tester, initial: '/admin/log', admin: admin);
      expect(find.text('alasan 0'), findsOneWidget);
      expect(find.text('alasan ${auditPageSize + 1}'), findsNothing);
      await tapKey(tester, 'load_more');
      expect(h.admin.calls, contains('auditLog:$auditPageSize'));
      await tester.scrollUntilVisible(find.text('alasan ${auditPageSize + 1}'), 300);
      expect(find.text('alasan ${auditPageSize + 1}'), findsOneWidget);
      // Sudah habis: tombol hilang.
      expect(find.byKey(const Key('load_more')), findsNothing);
    });

    testWidgets('Log kosong', (tester) async {
      await pumpAdmin(tester, initial: '/admin/log');
      expect(find.text('Belum ada catatan'), findsOneWidget);
    });
  });

  group('gerbang admin', () {
    testWidgets('admin sesi kuat membuka /admin', (tester) async {
      final h = await pumpAdmin(tester);
      expect(loc(h.router), '/admin');
    });

    testWidgets('pengguna biasa yang membuka /admin diarahkan ke /', (tester) async {
      final h = await pumpAdmin(tester, snapshot: fakeSnapshot());
      expect(loc(h.router), '/');
      expect(h.admin.calls, isEmpty);
    });

    testWidgets('klinik yang membuka /admin/klinik/c1 diarahkan ke /', (tester) async {
      final h = await pumpAdmin(
        tester,
        initial: '/admin/klinik/c1',
        snapshot: fakeSnapshot(methods: const {'password', 'totp'}, aal2: true, totpFactorId: 'f1', role: Role.clinic, consent: false),
      );
      expect(loc(h.router), '/');
      expect(h.admin.calls, isEmpty);
    });

    testWidgets('tamu yang membuka /admin diarahkan ke /', (tester) async {
      final h = await pumpAdmin(tester, snapshot: const AuthSnapshot.guest());
      expect(loc(h.router), '/');
    });

    testWidgets('akun admin tanpa authenticator (aal1) tidak melihat panel', (tester) async {
      final h = await pumpAdmin(
        tester,
        snapshot: fakeSnapshot(methods: const {'password'}, totpFactorId: 'f1', role: Role.admin, consent: false),
      );
      expect(loc(h.router), '/');
      expect(h.admin.calls, isEmpty);
    });

    testWidgets('admin: tab Akun menampilkan pintu ke panel admin', (tester) async {
      final h = await pumpAdmin(tester, initial: '/akun');
      await tester.tap(find.byKey(const Key('admin_panel')));
      await tester.pumpAndSettle();
      expect(loc(h.router), '/admin');
    });
  });

  group('tanpa overflow pada lebar 360 dan teks 2x (mode terang)', () {
    const narrow = Size(360, 800);
    final longClinic = ClinicFile(
      clinic: OwnClinic(
        id: 'c1',
        status: ClinicStatus.submitted,
        name: 'Klinik Pratama Sejahtera Bersama Medan Johor Raya',
        kind: 'pratama',
        address: 'Jl. Contoh Sangat Panjang Nomor 123 Kelurahan Contoh Kecamatan Medan Johor',
        district: 'Medan Johor',
        phone: '0611234567',
        license: submittedClinic.license,
      ),
    );

    testWidgets('layar pemeriksaan klinik', (tester) async {
      await pumpAdmin(tester, initial: '/admin/klinik/c1', admin: FakeAdminRepository()..file = longClinic, size: narrow, textScale: 2.0);
      expect(tester.takeException(), isNull);
      // Gulir satu per satu ke tiap bagian keputusan; tiap elemen harus ada dan tidak ada overflow.
      for (final k in [
        'open_oss',
        'open_sdmk',
        'check_license',
        'check_nib',
        'check_sip',
        'check_phone',
        'phone_source',
        'approve',
        'reason',
        'revise',
        'reject',
        'add_note',
      ]) {
        await tester.scrollUntilVisible(find.byKey(Key(k)), 200, scrollable: find.byType(Scrollable).first);
        expect(find.byKey(Key(k)), findsOneWidget, reason: k);
        expect(tester.takeException(), isNull, reason: k);
      }
    });

    testWidgets('dialog bekukan klinik', (tester) async {
      final approved = ClinicFile(clinic: OwnClinic(id: 'c2', status: ClinicStatus.approved, name: 'Klinik Mapan', license: submittedClinic.license));
      await pumpAdmin(tester, initial: '/admin/klinik/c2', admin: FakeAdminRepository()..file = approved, size: narrow, textScale: 2.0);
      await tapKey(tester, 'suspend');
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('layar pemeriksaan dokter', (tester) async {
      await pumpAdmin(tester, initial: '/admin/dokter/d1', size: narrow, textScale: 2.0);
      expect(tester.takeException(), isNull);
      for (final k in ['open_oss', 'open_sdmk', 'confirm_doctor_email', 'approve_doctor', 'reason', 'reject_doctor']) {
        await tester.scrollUntilVisible(find.byKey(Key(k)), 200, scrollable: find.byType(Scrollable).first);
        expect(find.byKey(Key(k)), findsOneWidget, reason: k);
        expect(tester.takeException(), isNull, reason: k);
      }
    });

    testWidgets('ringkasan', (tester) async {
      await pumpAdmin(tester, initial: '/admin', size: narrow, textScale: 2.0);
      expect(tester.takeException(), isNull);
      for (final k in ['count_waiting', 'count_approved', 'count_suspended', 'count_reports']) {
        await tester.scrollUntilVisible(find.byKey(Key(k)), 200, scrollable: find.byType(Scrollable).first);
        expect(find.byKey(Key(k)), findsOneWidget, reason: k);
        expect(tester.takeException(), isNull, reason: k);
      }
    });

    testWidgets('antrean', (tester) async {
      await pumpAdmin(tester, initial: '/admin/antrean', size: narrow, textScale: 2.0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('daftar klinik', (tester) async {
      await pumpAdmin(tester, initial: '/admin/klinik', size: narrow, textScale: 2.0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('log audit', (tester) async {
      final admin = FakeAdminRepository()
        ..log = [
          AuditEntry(
            id: 1,
            action: 'clinic_approved',
            actorId: 'abcdef12-0000-4000-8000-000000000000',
            target: 'clinic',
            targetId: 'c1',
            clinicName: 'Klinik Pratama Sejahtera Bersama Medan Johor Raya',
            reason: 'Alasan yang cukup panjang supaya teks membungkus beberapa baris di layar sempit',
            createdAt: DateTime.utc(2026, 12, 10, 3),
          ),
        ];
      await pumpAdmin(tester, initial: '/admin/log', admin: admin, size: narrow, textScale: 2.0);
      expect(tester.takeException(), isNull);
    });
  });

  group('log audit: siapa dan apa', () {
    testWidgets('menampilkan id ringkas pelaku, aksi, jenis target, dan nama klinik', (tester) async {
      final admin = FakeAdminRepository()
        ..log = [
          AuditEntry(
            id: 1,
            action: 'clinic_approved',
            actorId: 'abcdef12-0000-4000-8000-000000000000',
            target: 'clinic',
            targetId: 'c1',
            clinicName: 'Klinik Uji Sejahtera',
            createdAt: DateTime.utc(2026, 12, 10, 3),
          ),
        ];
      await pumpAdmin(tester, initial: '/admin/log', admin: admin);
      expect(find.textContaining('Oleh abcdef12'), findsOneWidget);
      expect(find.textContaining('klinik Klinik Uji Sejahtera'), findsOneWidget);
      expect(find.text('Klinik disetujui'), findsOneWidget);
    });

    testWidgets('pelaku kosong (skrip SQL) ditampilkan sebagai sistem', (tester) async {
      final admin = FakeAdminRepository()
        ..log = [AuditEntry(id: 1, action: 'admin_promoted', target: 'user', createdAt: DateTime.utc(2026, 12, 10, 3))];
      await pumpAdmin(tester, initial: '/admin/log', admin: admin);
      expect(find.textContaining('Oleh sistem'), findsOneWidget);
    });
  });

  group('gerbang tambahan (widget)', () {
    testWidgets('mitra yang perlu masuk dengan password membuka /admin: ke /mitra/masuk', (tester) async {
      final h = await pumpAdmin(
        tester,
        snapshot: fakeSnapshot(methods: const {'otp'}, role: Role.admin, consent: false),
      );
      expect(loc(h.router), '/mitra/masuk');
      expect(h.admin.calls, isEmpty);
    });
  });

  group('baris nomor formulir', () {
    testWidgets('disembunyikan bila kedua nomor kosong', (tester) async {
      final file = ClinicFile(
        clinic: const OwnClinic(id: 'c1', status: ClinicStatus.submitted, name: 'Klinik Tanpa Nomor'),
      );
      await pumpAdmin(tester, initial: '/admin/klinik/c1', admin: FakeAdminRepository()..file = file);
      expect(find.textContaining('Jangan pakai nomor ini'), findsNothing);
      expect(find.byKey(const Key('phone_source')), findsOneWidget);
    });
  });
}
