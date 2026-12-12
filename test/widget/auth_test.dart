import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;
import 'package:klinikku/core/links.dart';
import 'package:klinikku/data/auth_repository.dart';
import 'package:klinikku/data/catalog_repository.dart';
import 'package:klinikku/data/patient_repository.dart';
import 'package:klinikku/core/prescription_pdf.dart';
import 'package:klinikku/state/booking_draft.dart';
import 'package:klinikku/models/account.dart';
import 'package:klinikku/router.dart';
import 'package:klinikku/state/session.dart';

import '../fakes/fake_auth_repository.dart';
import '../fakes/fake_catalog_repository.dart';
import '../fakes/fake_patient_repository.dart';

String loc(GoRouter r) => r.routeInformationProvider.value.uri.toString();

Future<(GoRouter, Session)> pumpApp(WidgetTester tester, FakeAuthRepository repo, {String initial = '/'}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final session = Session(repo);
  final router = buildRouter(session, initialLocation: initial);
  addTearDown(router.dispose);
  addTearDown(session.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<AuthRepository>.value(value: repo),
        Provider<CatalogRepository>.value(value: FakeCatalogRepository()),
        Provider<PatientRepository>.value(value: FakePatientRepository()),
        ChangeNotifierProvider<BookingDraft>.value(value: BookingDraft(store: MemoryDraftStore())),
        Provider<PdfSharer>.value(value: (bytes, name) async {}),
        Provider<UrlOpener>.value(value: (u) async => true),
        ChangeNotifierProvider<Session>.value(value: session),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return (router, session);
}

void main() {
  testWidgets('tamu membuka / tanpa diarahkan', (tester) async {
    final (router, _) = await pumpApp(tester, FakeAuthRepository());
    expect(loc(router), '/');
    expect(find.text('Masuk'), findsOneWidget);
  });

  testWidgets('rute yang perlu login mengarah ke /masuk?next= lalu kembali ke next', (tester) async {
    final repo = FakeAuthRepository();
    final (router, session) = await pumpApp(tester, repo, initial: '/janji/baru');
    expect(loc(router), '/masuk?next=%2Fjanji%2Fbaru');

    repo.snapshot = fakeSnapshot();
    await session.refresh();
    await tester.pumpAndSettle();
    expect(loc(router), '/janji/baru');
  });

  testWidgets('next dibawa utuh dengan query-nya', (tester) async {
    final repo = FakeAuthRepository();
    final (router, session) = await pumpApp(tester, repo, initial: '/janji/baru?dokter=3');
    expect(Uri.parse(loc(router)).queryParameters['next'], '/janji/baru?dokter=3');
    repo.snapshot = fakeSnapshot();
    await session.refresh();
    await tester.pumpAndSettle();
    expect(loc(router), '/janji/baru?dokter=3');
  });

  for (final evil in ['https://jahat.id', '//jahat.id']) {
    testWidgets('next bukan path internal ($evil) diganti /', (tester) async {
      final repo = FakeAuthRepository();
      final (router, session) = await pumpApp(tester, repo, initial: '/masuk?next=${Uri.encodeQueryComponent(evil)}');
      repo.snapshot = fakeSnapshot();
      await session.refresh();
      await tester.pumpAndSettle();
      expect(loc(router), '/');
    });
  }

  testWidgets('layar masuk user tidak punya kolom password', (tester) async {
    await pumpApp(tester, FakeAuthRepository(), initial: '/masuk');
    expect(find.byType(TextField), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.obscureText, isFalse);
    expect(find.widgetWithText(TextField, 'Password'), findsNothing);
    expect(find.text('Lanjut dengan Google'), findsNothing, reason: 'googleWebClientId kosong');
  });

  testWidgets('mengirim kode email lalu membuka layar kode, dan kode benar masuk', (tester) async {
    final repo = FakeAuthRepository();
    final (router, session) = await pumpApp(tester, repo, initial: '/masuk?next=%2Fjanji%2Fbaru');
    await tester.enterText(find.byKey(const Key('email')), 'budi@contoh.id');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
    expect(repo.calls, ['sendEmailCode:budi@contoh.id']);
    expect(loc(router), startsWith('/masuk/kode'));

    repo.snapshot = fakeSnapshot();
    await tester.enterText(find.byKey(const Key('code')), '123456');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
    expect(repo.calls.last, 'verifyEmailCode:budi@contoh.id:123456');
    expect(session.stage, SessionStage.ready);
    expect(loc(router), '/janji/baru');
  });

  testWidgets('email tidak valid tidak dikirim', (tester) async {
    final repo = FakeAuthRepository();
    await pumpApp(tester, repo, initial: '/masuk');
    await tester.enterText(find.byKey(const Key('email')), 'salah');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
    expect(repo.calls, isEmpty);
    expect(find.text('Format email tidak valid'), findsOneWidget);
  });

  testWidgets('galat repositori ditampilkan sebagai pesan aman', (tester) async {
    final repo = FakeAuthRepository()..failWith = StateError('stack rahasia');
    await pumpApp(tester, repo, initial: '/masuk');
    await tester.enterText(find.byKey(const Key('email')), 'budi@contoh.id');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('rahasia'), findsNothing);
    expect(find.text('Terjadi kesalahan. Coba lagi.'), findsOneWidget);
  });

  testWidgets('password mitra 11 karakter ditolak, 12 diterima', (tester) async {
    final repo = FakeAuthRepository();
    await pumpApp(tester, repo, initial: '/mitra/daftar');
    await tester.enterText(find.byKey(const Key('email')), 'klinik@contoh.id');
    await tester.enterText(find.byKey(const Key('password')), 'abcdefghijk'); // 11
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
    expect(repo.calls, isEmpty);
    expect(find.text('Password minimal 12 karakter'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('password')), 'abcdefghijkl'); // 12
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
    expect(repo.calls, ['signUpPartner:klinik@contoh.id:abcdefghijkl']);
    expect(find.byKey(const Key('code')), findsOneWidget, reason: 'lanjut ke langkah kode verifikasi');
  });

  testWidgets('mitra tanpa TOTP diarahkan ke pendaftaran authenticator', (tester) async {
    final repo = FakeAuthRepository()..snapshot = fakeSnapshot(methods: {'password'}, role: Role.clinic);
    final (router, _) = await pumpApp(tester, repo, initial: '/janji/baru');
    expect(loc(router), startsWith('/mitra/mfa/daftar'));
    expect(find.text('JBSWY3DPEHPK3PXP'), findsOneWidget);
  });

  testWidgets('mitra dengan TOTP terdaftar diminta kode authenticator', (tester) async {
    final repo = FakeAuthRepository()..snapshot = fakeSnapshot(methods: {'password'}, role: Role.doctor, totpFactorId: 'f9');
    final (router, session) = await pumpApp(tester, repo, initial: '/janji/baru');
    expect(loc(router), startsWith('/mitra/mfa'));
    repo.snapshot = fakeSnapshot(methods: {'password', 'totp'}, aal2: true, role: Role.doctor, totpFactorId: 'f9');
    await tester.enterText(find.byKey(const Key('code')), '654321');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
    expect(repo.calls.last, 'verifyTotp:f9:654321');
    expect(session.stage, SessionStage.ready);
    expect(loc(router), '/janji/baru');
  });

  testWidgets('mitra yang masuk lewat kode email diarahkan ke login password', (tester) async {
    final repo = FakeAuthRepository()..snapshot = fakeSnapshot(methods: {'otp'}, role: Role.clinic);
    final (router, session) = await pumpApp(tester, repo, initial: '/janji/baru');
    expect(session.stage, SessionStage.needsPasswordSignIn);
    expect(loc(router), startsWith('/mitra/masuk'));
    expect(find.byKey(const Key('password')), findsOneWidget);
  });

  testWidgets('profil belum lengkap: wajib persetujuan sebelum kirim', (tester) async {
    final repo = FakeAuthRepository()..snapshot = fakeSnapshot(consent: false);
    final (router, session) = await pumpApp(tester, repo, initial: '/janji/baru');
    expect(loc(router), startsWith('/masuk/lengkapi'));

    await tester.enterText(find.byKey(const Key('name')), 'Budi Santoso');
    await tester.enterText(find.byKey(const Key('phone')), '081234567890');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
    expect(repo.calls, isEmpty);

    await tester.tap(find.byKey(const Key('consent')));
    repo.snapshot = fakeSnapshot();
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
    expect(repo.calls, ['completeProfile:Budi Santoso:081234567890:true']);
    expect(session.stage, SessionStage.ready);
    expect(loc(router), '/janji/baru');
  });

  testWidgets('gagal memuat akun: layar coba lagi, bukan UI tamu; coba lagi memulihkan', (tester) async {
    final repo = FakeAuthRepository()..snapshot = fakeSnapshot();
    final failing = _FlakyRepo(repo);
    final session = Session(failing);
    final router = buildRouter(session);
    addTearDown(router.dispose);
    addTearDown(session.dispose);
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AuthRepository>.value(value: failing),
          Provider<CatalogRepository>.value(value: FakeCatalogRepository()),
        Provider<PatientRepository>.value(value: FakePatientRepository()),
        ChangeNotifierProvider<BookingDraft>.value(value: BookingDraft(store: MemoryDraftStore())),
        Provider<PdfSharer>.value(value: (bytes, name) async {}),
          Provider<UrlOpener>.value(value: (u) async => true),
          ChangeNotifierProvider<Session>.value(value: session),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(session.stage, SessionStage.loadFailed);
    expect(loc(router), startsWith('/gagal-muat'));
    expect(find.text('Tidak dapat memuat akun'), findsOneWidget);
    expect(find.text('Masuk'), findsNothing);

    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('signOut'));
    expect(session.stage, SessionStage.guest);
  });

  testWidgets('gagal memuat akun: Coba lagi memanggil refresh dan pulih', (tester) async {
    final repo = FakeAuthRepository()..snapshot = fakeSnapshot();
    final flaky = _FlakyRepo(repo);
    final session = Session(flaky);
    final router = buildRouter(session, initialLocation: '/janji/baru');
    addTearDown(router.dispose);
    addTearDown(session.dispose);
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AuthRepository>.value(value: flaky),
          Provider<CatalogRepository>.value(value: FakeCatalogRepository()),
        Provider<PatientRepository>.value(value: FakePatientRepository()),
        ChangeNotifierProvider<BookingDraft>.value(value: BookingDraft(store: MemoryDraftStore())),
        Provider<PdfSharer>.value(value: (bytes, name) async {}),
          Provider<UrlOpener>.value(value: (u) async => true),
          ChangeNotifierProvider<Session>.value(value: session),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(session.stage, SessionStage.loadFailed);
    flaky.failing = false;
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
    expect(session.stage, SessionStage.ready);
    expect(loc(router), '/janji/baru');
  });

  group('atur ulang password', () {
    Future<FakeAuthRepository> openReset(WidgetTester tester) async {
      final repo = FakeAuthRepository();
      await pumpApp(tester, repo, initial: '/mitra/atur-ulang');
      await tester.enterText(find.byKey(const Key('email')), 'klinik@contoh.id');
      await tester.tap(find.byKey(const Key('submit')));
      await tester.pumpAndSettle();
      expect(repo.calls, ['sendPasswordReset:klinik@contoh.id']);
      return repo;
    }

    testWidgets('teks tidak menyebut tautan dan meminta kode', (tester) async {
      await openReset(tester);
      expect(find.textContaining('tautan'), findsNothing);
      expect(find.byKey(const Key('code')), findsOneWidget);
      expect(find.byKey(const Key('password')), findsOneWidget);
    });

    testWidgets('password baru 11 karakter ditolak, 12 diterima, sukses menuju masuk', (tester) async {
      final repo = await openReset(tester);
      await tester.enterText(find.byKey(const Key('code')), '123456');
      await tester.enterText(find.byKey(const Key('password')), 'abcdefghijk');
      await tester.tap(find.byKey(const Key('submit')));
      await tester.pumpAndSettle();
      expect(repo.calls.length, 1);
      expect(find.text('Password minimal 12 karakter'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('password')), 'abcdefghijkl');
      await tester.tap(find.byKey(const Key('submit')));
      await tester.pumpAndSettle();
      expect(repo.calls.last, 'resetPassword:klinik@contoh.id:123456:abcdefghijkl:');
      expect(find.text('Password berhasil diganti. Silakan masuk dengan password baru.'), findsOneWidget);
    });

    testWidgets('kode salah menampilkan pesan aman', (tester) async {
      final repo = await openReset(tester);
      repo.failWith = const AuthException('Token has expired or is invalid', code: 'otp_expired');
      await tester.enterText(find.byKey(const Key('code')), '000000');
      await tester.enterText(find.byKey(const Key('password')), 'abcdefghijkl');
      await tester.tap(find.byKey(const Key('submit')));
      await tester.pumpAndSettle();
      expect(find.text('Kode salah atau sudah kedaluwarsa.'), findsOneWidget);
      expect(find.textContaining('Token has'), findsNothing);
    });
  });
}

/// Pembungkus yang membuat loadSnapshot gagal selama [failing].
class _FlakyRepo extends FakeAuthRepository {
  _FlakyRepo(this.inner);
  final FakeAuthRepository inner;
  bool failing = true;

  @override
  Future<AuthSnapshot> loadSnapshot() async {
    if (failing) throw StateError('offline');
    return inner.loadSnapshot();
  }

  @override
  Future<void> signOut() async {
    await inner.signOut();
    failing = false;
    snapshot = const AuthSnapshot.guest();
    inner.snapshot = const AuthSnapshot.guest();
  }
}
