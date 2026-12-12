import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/errors.dart';
import 'package:klinikku/core/reminders.dart';
import 'package:klinikku/models/account.dart';
import 'package:provider/provider.dart';

import '../fakes/browse_harness.dart';
import '../fakes/fake_auth_repository.dart';
import '../fakes/fake_patient_repository.dart';
import '../fakes/fake_reminder_scheduler.dart';

Finder k(String key) => find.byKey(Key(key));

Future<void> reveal(WidgetTester t, String key) async {
  await t.scrollUntilVisible(k(key), 200, scrollable: find.byType(Scrollable).first);
  await t.ensureVisible(k(key));
  await t.pumpAndSettle(const Duration(milliseconds: 100));
}

bool buttonEnabled(WidgetTester t, String key) => t.widget<ButtonStyleButton>(k(key)).onPressed != null;

Future<Harness> open(WidgetTester t, {FakePatientRepository? patient, FakeReminderScheduler? scheduler, Size size = const Size(400, 900), double scale = 1.0}) =>
    pump(t, signedIn: true, initial: '/akun/hapus', patient: patient, size: size, textScale: scale, extra: [if (scheduler != null) Provider<ReminderScheduler>.value(value: scheduler)]);

void main() {
  group('privasi', () {
    testWidgets('akun menautkan Privasi dan Hapus akun; privasi menjelaskan siapa membaca apa dan batasnya', (tester) async {
      await pump(tester, signedIn: true, initial: '/akun');
      await reveal(tester, 'privacy');
      await reveal(tester, 'delete_account');
      await tester.tap(k('privacy'));
      await tester.pumpAndSettle();
      expect(find.text('Siapa membaca apa'), findsOneWidget);
      expect(find.textContaining('Dokter penulis'), findsOneWidget);
      expect(find.textContaining('Klinik: nama, nomor telepon'), findsOneWidget);
      expect(find.textContaining('Admin KlinikKu'), findsOneWidget);
      final list = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(find.textContaining('Pengelola database'), 200, scrollable: list);
      expect(find.textContaining('Pengelola database'), findsOneWidget);
      await tester.scrollUntilVisible(find.textContaining('OpenStreetMap'), 200, scrollable: list);
      expect(find.textContaining('OpenStreetMap'), findsOneWidget);
    });
  });

  group('hapus akun', () {
    testWidgets('tombol aktif hanya bila mengetik HAPUS persis; konfirmasi bisa dibatalkan', (tester) async {
      final repo = FakePatientRepository();
      await open(tester, patient: repo);
      expect(find.textContaining('Janji mendatang dibatalkan'), findsOneWidget);
      expect(find.textContaining('Rekam medis tetap tersimpan'), findsOneWidget);
      await reveal(tester, 'delete-account');
      expect(buttonEnabled(tester, 'delete-account'), isFalse);
      await tester.enterText(k('confirm-word'), 'hapus');
      await tester.pump();
      expect(buttonEnabled(tester, 'delete-account'), isFalse, reason: 'huruf kecil tidak cukup');
      await tester.enterText(k('confirm-word'), 'HAPUS ');
      await tester.pump();
      expect(buttonEnabled(tester, 'delete-account'), isFalse);
      await tester.enterText(k('confirm-word'), 'HAPUS');
      await tester.pump();
      expect(buttonEnabled(tester, 'delete-account'), isTrue);

      await tester.tap(k('delete-account'));
      await tester.pumpAndSettle();
      expect(find.text('Hapus akun sekarang?'), findsOneWidget);
      await tester.tap(k('dialog-cancel'));
      await tester.pumpAndSettle();
      expect(repo.calls, isEmpty);
    });

    testWidgets('berhasil: memanggil server, membersihkan pilihan janji dan pengingat, lalu keluar', (tester) async {
      final repo = FakePatientRepository();
      final scheduler = FakeReminderScheduler();
      final h = await open(tester, patient: repo, scheduler: scheduler);
      await h.draft.select(doctorId: 'd1', date: DateTime.utc(2026, 12, 14), startsAt: DateTime.utc(2026, 12, 14, 2));
      expect(h.draft.hasChoice, isTrue);
      await tester.enterText(k('confirm-word'), 'HAPUS');
      await reveal(tester, 'delete-account');
      await tester.tap(k('delete-account'));
      await tester.pumpAndSettle();
      await tester.tap(k('dialog-confirm'));
      await tester.pumpAndSettle();
      expect(repo.calls, ['deleteAccount']);
      expect(h.draft.hasChoice, isFalse);
      expect(h.store.values, isEmpty);
      expect(scheduler.syncCalls, 1);
      expect(scheduler.scheduled, isEmpty);
      expect(h.auth.calls, contains('signOut'));
      expect(loc(h.router), '/');
    });

    testWidgets('ketukan ganda hanya satu panggilan', (tester) async {
      final gate = Completer<void>();
      final repo = FakePatientRepository()..deleteGate = gate.future;
      await open(tester, patient: repo);
      await tester.enterText(k('confirm-word'), 'HAPUS');
      await reveal(tester, 'delete-account');
      await tester.tap(k('delete-account'));
      await tester.pumpAndSettle();
      await tester.tap(k('dialog-confirm'));
      await tester.pump();
      await tester.pump();
      expect(buttonEnabled(tester, 'delete-account'), isFalse, reason: 'terkunci selama memproses');
      await tester.tap(k('delete-account'), warnIfMissed: false);
      await tester.pump();
      expect(repo.calls, ['deleteAccount']);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();
      expect(repo.calls, ['deleteAccount']);
    });

    testWidgets('gagal: pesan aman, tetap masuk, data lokal tidak disentuh', (tester) async {
      final repo = FakePatientRepository()..deleteError = businessError('account_in_use');
      final scheduler = FakeReminderScheduler();
      final h = await open(tester, patient: repo, scheduler: scheduler);
      await h.draft.select(doctorId: 'd1', date: DateTime.utc(2026, 12, 14), startsAt: DateTime.utc(2026, 12, 14, 2));
      await tester.enterText(k('confirm-word'), 'HAPUS');
      await reveal(tester, 'delete-account');
      await tester.tap(k('delete-account'));
      await tester.pumpAndSettle();
      await tester.tap(k('dialog-confirm'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hubungi admin KlinikKu'), findsOneWidget);
      expect(h.draft.hasChoice, isTrue);
      expect(scheduler.syncCalls, 0);
      expect(h.auth.calls, isNot(contains('signOut')));
      expect(loc(h.router), '/akun/hapus');
    });

    testWidgets('jawaban hilang lalu coba lagi: forbidden + akun sudah tidak ada = dianggap berhasil, keluar', (tester) async {
      final repo = FakePatientRepository()..loseDeleteResponse = true;
      final scheduler = FakeReminderScheduler();
      final h = await open(tester, patient: repo, scheduler: scheduler);
      await h.draft.select(doctorId: 'd1', date: DateTime.utc(2026, 12, 14), startsAt: DateTime.utc(2026, 12, 14, 2));
      await tester.enterText(k('confirm-word'), 'HAPUS');
      await reveal(tester, 'delete-account');
      await tester.tap(k('delete-account'));
      await tester.pumpAndSettle();
      await tester.tap(k('dialog-confirm'));
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada koneksi internet.'), findsOneWidget);
      expect(loc(h.router), '/akun/hapus');
      // Server sudah menghapus: profil tidak ada lagi saat sesi dimuat ulang.
      h.auth.snapshot = fakeSnapshot(withAccount: false);
      await reveal(tester, 'delete-account');
      await tester.tap(k('delete-account'));
      await tester.pumpAndSettle();
      await tester.tap(k('dialog-confirm'));
      await tester.pumpAndSettle();
      expect(repo.calls, ['deleteAccount', 'deleteAccount']);
      expect(find.textContaining('Hubungi admin KlinikKu'), findsNothing);
      expect(h.draft.hasChoice, isFalse);
      expect(scheduler.syncCalls, 1);
      expect(h.auth.calls, contains('signOut'));
      expect(loc(h.router), '/');
    });

    testWidgets('forbidden saat akun masih ada (mitra): tetap di layar dengan penjelasan, tidak keluar', (tester) async {
      final repo = FakePatientRepository()..deleteError = businessError('forbidden');
      final h = await pump(tester, signedIn: true, initial: '/akun/hapus', patient: repo);
      await tester.enterText(k('confirm-word'), 'HAPUS');
      // Peran berubah menjadi mitra di server selagi layar terbuka.
      h.auth.snapshot = fakeSnapshot(role: Role.clinic, methods: const {'password', 'totp'}, aal2: true, totpFactorId: 'f1');
      await reveal(tester, 'delete-account');
      await tester.tap(k('delete-account'));
      await tester.pumpAndSettle();
      await tester.tap(k('dialog-confirm'));
      await tester.pumpAndSettle();
      expect(h.auth.calls, isNot(contains('signOut')));
      expect(loc(h.router), '/akun/hapus');
      expect(k('partner-notice'), findsOneWidget);
    });

    testWidgets('mitra melihat penjelasan, bukan tombol hapus', (tester) async {
      await pump(
        tester,
        snapshot: fakeSnapshot(role: Role.clinic, methods: const {'password', 'totp'}, aal2: true, totpFactorId: 'f1'),
        initial: '/akun/hapus',
      );
      expect(k('partner-notice'), findsOneWidget);
      expect(find.textContaining('Hubungi admin KlinikKu'), findsOneWidget);
      expect(k('delete-account'), findsNothing);
      expect(k('confirm-word'), findsNothing);
    });
  });

  for (final w in [360.0, 1280.0]) {
    testWidgets('tanpa overflow: privasi dan hapus akun lebar $w skala 2.0', (tester) async {
      await pump(tester, signedIn: true, initial: '/akun/privasi', size: Size(w, 900), textScale: 2.0);
      await reveal(tester, 'open_delete_account');
      expect(tester.takeException(), isNull);
      expect(tester.getSize(k('open_delete_account')).height, greaterThanOrEqualTo(48));
      await tester.tap(k('open_delete_account'));
      await tester.pumpAndSettle();
      await reveal(tester, 'confirm-word');
      await tester.enterText(k('confirm-word'), 'HAPUS');
      await reveal(tester, 'delete-account');
      expect(tester.getSize(k('delete-account')).height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    });
  }
}
