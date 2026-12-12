import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/errors.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:klinikku/models/appointment.dart';
import 'package:klinikku/state/session.dart';

import '../fakes/browse_harness.dart';
import '../fakes/fake_auth_repository.dart';
import '../fakes/fake_patient_repository.dart';

Finder k(String key) => find.byKey(Key(key));

/// Menggulir ke kontrol (daftar dibangun malas) dan memastikan terlihat sebelum disentuh.
Future<void> reveal(WidgetTester t, String key) async {
  await t.scrollUntilVisible(k(key), 200, scrollable: find.byType(Scrollable).first);
  await t.ensureVisible(k(key));
  await t.pumpAndSettle(const Duration(milliseconds: 100));
}

void main() {
  group('kode pasien', () {
    testWidgets('membuat kode 8 karakter dengan QR, hitung mundur 10 menit, lalu kedaluwarsa dan buat ulang', (tester) async {
      final repo = FakePatientRepository();
      var now = testNow;
      Future<void> elapse(WidgetTester t, Duration d) async {
        now = now.add(d);
        await t.pump(d);
      }

      await pump(tester, signedIn: true, initial: '/akun/kode-pasien', patient: repo, clock: () => now);
      expect(find.textContaining('berobat langsung'), findsOneWidget);
      expect(k('code'), findsNothing); // tidak membuat kode sendiri (membuat kode baru membatalkan yang lama)
      await tester.tap(k('generate'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(repo.calls, ['code']);
      expect(find.text('ABCD2345'), findsOneWidget);
      expect(find.text('Berlaku 10:00 lagi'), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);

      await elapse(tester, const Duration(seconds: 61));
      expect(find.text('Berlaku 08:59 lagi'), findsOneWidget);

      await elapse(tester, const Duration(seconds: 540));
      expect(k('expired'), findsOneWidget);
      expect(k('code'), findsNothing);

      repo.patientCode = 'ZZZZ9999';
      await tester.tap(k('generate'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(find.text('ZZZZ9999'), findsOneWidget);
      expect(find.text('Berlaku 10:00 lagi'), findsOneWidget);
      // Dibekukan lama (timer tidak jalan) lalu lanjut: hitung mundur tetap mengikuti jam, bukan jumlah ketukan.
      now = now.add(const Duration(minutes: 4));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Berlaku 06:00 lagi'), findsOneWidget);
      // Timer harus dihentikan sebelum tes berakhir.
      await elapse(tester, const Duration(seconds: 601));
    });

    testWidgets('gagal membuat kode menampilkan pesan aman', (tester) async {
      final repo = _FailingCodeRepo();
      await pump(tester, signedIn: true, initial: '/akun/kode-pasien', patient: repo);
      await tester.tap(k('generate'));
      await tester.pumpAndSettle();
      expect(find.text('Anda tidak memiliki izin untuk tindakan ini. Periksa akun Anda atau lengkapi profil.'), findsOneWidget);
    });
  });

  group('profil kesehatan', () {
    testWidgets('menyimpan jenis kelamin dan alergi; semuanya opsional', (tester) async {
      final repo = FakePatientRepository();
      await pump(tester, signedIn: true, initial: '/akun/kesehatan', patient: repo);
      await tester.tap(k('save'));
      await tester.pumpAndSettle();
      expect(repo.calls.last, 'saveHealth:null:null:');
      await tester.tap(k('gender-P'));
      await tester.enterText(k('allergies'), 'Alergi penisilin');
      await tester.tap(k('save'));
      await tester.pumpAndSettle();
      expect(repo.calls.last, 'saveHealth:null:P:Alergi penisilin');
      expect(repo.healthWrites, ['insert', 'update']); // pertama INSERT, berikutnya UPDATE (bukan upsert)
      expect(k('saved'), findsOneWidget);
    });

    testWidgets('data tersimpan dimuat, tanggal lahir tampil dan bisa dihapus', (tester) async {
      final repo = FakePatientRepository()..health = HealthProfile(birthDate: DateTime.utc(1990, 5, 17), gender: 'L', allergies: 'Debu');
      await pump(tester, signedIn: true, initial: '/akun/kesehatan', patient: repo);
      expect(find.text('17 Mei 1990'), findsOneWidget);
      expect(find.text('Debu'), findsOneWidget);
      await tester.tap(k('birth-clear'));
      await tester.pump();
      await tester.tap(k('save'));
      await tester.pumpAndSettle();
      expect(repo.calls.last, 'saveHealth:null:L:Debu');
    });
  });

  testWidgets('tab Akun pasien menampilkan Profil kesehatan dan Kode pasien', (tester) async {
    final h = await pump(tester, signedIn: true, initial: '/akun');
    await tester.tap(k('patient_code'));
    await tester.pumpAndSettle();
    expect(find.text('Buat kode'), findsOneWidget);
    expect(h.patient.calls, isEmpty);
  });

  group('akun mitra tanpa password di layar lengkapi profil', () {
    testWidgets('account_in_use: penjelasan, tombol ke halaman mitra, dan Keluar', (tester) async {
      final h = await pump(tester, snapshot: fakeSnapshot(consent: false), initial: '/masuk/lengkapi');
      expect(h.session.stage, SessionStage.needsProfile);
      h.auth.failWith = businessError('account_in_use');
      await tester.enterText(k('name'), 'Budi Santoso');
      await tester.enterText(k('phone'), '081234567890');
      await tester.tap(k('consent'));
      await tester.tap(k('submit'));
      await tester.pumpAndSettle();
      expect(find.text('Akun ini dipakai untuk klinik/dokter. Masuk lewat halaman mitra.'), findsOneWidget);
      expect(k('to-partner'), findsOneWidget);
      expect(k('sign-out'), findsOneWidget);

      h.auth.failWith = null; // keluar sendiri berhasil
      await tester.tap(k('to-partner'));
      await tester.pumpAndSettle();
      expect(h.auth.calls, contains('signOut'));
      expect(loc(h.router), startsWith('/mitra/masuk'));
    });

    testWidgets('account_in_use: Keluar mengakhiri sesi', (tester) async {
      final h = await pump(tester, snapshot: fakeSnapshot(consent: false), initial: '/masuk/lengkapi');
      h.auth.failWith = businessError('account_in_use');
      await tester.enterText(k('name'), 'Budi Santoso');
      await tester.enterText(k('phone'), '081234567890');
      await tester.tap(k('consent'));
      await tester.tap(k('submit'));
      await tester.pumpAndSettle();
      h.auth.failWith = null;
      await tester.tap(k('sign-out'));
      await tester.pumpAndSettle();
      expect(h.session.stage, SessionStage.guest);
    });

    testWidgets('galat lain tetap berupa teks galat biasa', (tester) async {
      final h = await pump(tester, snapshot: fakeSnapshot(consent: false), initial: '/masuk/lengkapi');
      h.auth.failWith = businessError('invalid_phone');
      await tester.enterText(k('name'), 'Budi Santoso');
      await tester.enterText(k('phone'), '081234567890');
      await tester.tap(k('consent'));
      await tester.tap(k('submit'));
      await tester.pumpAndSettle();
      expect(find.text('Nomor telepon tidak valid.'), findsOneWidget);
      expect(k('partner-account-notice'), findsNothing);
    });

    testWidgets('tanpa overflow: pemberitahuan akun mitra lebar 360 skala 2.0', (tester) async {
      final h = await pump(tester, snapshot: fakeSnapshot(consent: false), initial: '/masuk/lengkapi', size: const Size(360, 900), textScale: 2.0);
      h.auth.failWith = businessError('account_in_use');
      await tester.enterText(k('name'), 'Budi Santoso');
      await tester.enterText(k('phone'), '081234567890');
      await reveal(tester, 'consent');
      await tester.tap(k('consent'));
      await reveal(tester, 'submit');
      await tester.tap(k('submit'));
      await tester.pumpAndSettle();
      await reveal(tester, 'to-partner');
      await reveal(tester, 'sign-out');
      expect(tester.takeException(), isNull);
    });
  });

  for (final w in [360.0, 1280.0]) {
    testWidgets('tanpa overflow: kode pasien, profil kesehatan, akun lebar $w skala 2.0', (tester) async {
      final repo = FakePatientRepository()..health = HealthProfile(birthDate: DateTime.utc(1990, 5, 17), gender: 'P', allergies: 'Penisilin dan kacang ' * 5);
      await pump(tester, signedIn: true, initial: '/akun/kode-pasien', patient: repo, size: Size(w, 900), textScale: 2.0);
      await reveal(tester, 'generate');
      await tester.tap(k('generate'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      for (final key in ['code', 'countdown', 'copy', 'generate']) {
        await reveal(tester, key);
      }
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 601));

      await pump(tester, signedIn: true, initial: '/akun/kesehatan', patient: repo, size: Size(w, 900), textScale: 2.0);
      for (final key in ['birth', 'gender-P', 'allergies', 'save']) {
        await reveal(tester, key);
      }
      expect(tester.takeException(), isNull);

      await pump(tester, signedIn: true, initial: '/akun', size: Size(w, 900), textScale: 2.0);
      for (final key in ['health_profile', 'patient_code']) {
        await reveal(tester, key);
      }
      expect(tester.takeException(), isNull);
    });
  }
}

class _FailingCodeRepo extends FakePatientRepository {
  @override
  Future<String> createPatientCode() async => throw businessError('forbidden');
}
