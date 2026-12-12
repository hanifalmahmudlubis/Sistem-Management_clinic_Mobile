import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/errors.dart';
import 'package:klinikku/core/safe_next.dart';
import 'package:klinikku/data/auth_repository.dart';
import 'package:klinikku/models/appointment.dart';
import 'package:klinikku/state/booking_draft.dart';

import '../fakes/browse_harness.dart';
import '../fakes/fake_auth_repository.dart';
import '../fakes/fake_patient_repository.dart';

final nine = DateTime.utc(2026, 12, 14, 2); // 09.00 WIB
Finder slot(DateTime utc) => find.byKey(Key('slot-${utc.toIso8601String()}'));
final confirmBtn = find.byKey(const Key('confirm'));
const bookingUrl = '/janji/pilih?dokter=dr1&tanggal=2026-12-14';

Future<void> tapConfirm(WidgetTester t) async {
  await t.scrollUntilVisible(confirmBtn, 200, scrollable: find.byType(Scrollable).first);
  await t.ensureVisible(confirmBtn);
  await t.pump();
  await t.tap(confirmBtn);
  await t.pump();
}

void main() {
  testWidgets('tamu memilih jam, masuk, melengkapi profil, kembali dengan pilihan utuh lalu konfirmasi', (tester) async {
    final h = await pump(tester, initial: bookingUrl);
    await tester.tap(slot(nine));
    await tester.pump();
    expect(find.byKey(const Key('choice-summary')), findsOneWidget);
    expect(find.text('Buat janji'), findsWidgets); // tamu: tombol Buat janji, belum ada kolom keluhan
    expect(find.byKey(const Key('complaint')), findsNothing);

    await tester.scrollUntilVisible(confirmBtn, 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(confirmBtn);
    await tester.tap(confirmBtn);
    await tester.pumpAndSettle();
    final next = Uri.parse(loc(h.router)).queryParameters['next']!;
    expect(loc(h.router), startsWith('/masuk?next='));
    expect(next, startsWith('/janji/baru?dokter=dr1'));
    expect(safeNext(next), next); // lolos pembersih next
    expect(h.draft.doctorId, 'dr1');

    // Masuk dengan profil belum lengkap -> lengkapi -> kembali.
    h.auth.snapshot = fakeSnapshot(consent: false);
    await h.session.refresh();
    await tester.pumpAndSettle();
    expect(loc(h.router), startsWith('/masuk/lengkapi'));
    await tester.enterText(find.byKey(const Key('name')), 'Budi Santoso');
    await tester.enterText(find.byKey(const Key('phone')), '081234567890');
    await tester.tap(find.byKey(const Key('consent')));
    h.auth.snapshot = fakeSnapshot();
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();

    expect(loc(h.router), startsWith('/janji/baru'));
    expect(find.byKey(const Key('choice-summary')), findsOneWidget);
    expect(find.textContaining('09.00 WIB'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('complaint')), 'Demam tiga hari');
    await tapConfirm(tester);
    await tester.pumpAndSettle();
    expect(h.patient.calls.where((c) => c.startsWith('book:')), ['book:dr1:${nine.toIso8601String()}:Demam tiga hari']);
    expect(loc(h.router), '/janji/selesai/a-new');
    expect(h.draft.doctorId, isNull); // draf dibersihkan setelah berhasil
    expect(h.store.values, isEmpty);
  });

  testWidgets('pilihan utuh setelah aplikasi dimuat ulang (OAuth web); keluhan tidak ikut', (tester) async {
    final store = MemoryDraftStore();
    final before = BookingDraft(store: store, clock: () => testNow);
    before.setComplaint('Rahasia keluhan');
    await before.select(doctorId: 'dr1', date: DateTime.utc(2026, 12, 14), startsAt: nine);
    expect(store.values.values.join(), isNot(contains('Rahasia')));

    final h = await pump(tester, signedIn: true, store: store);
    await h.draft.restore(); // aplikasi baru: draf memuat dari penyimpanan
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('resume-booking')), findsOneWidget);
    await tester.tap(find.byKey(const Key('resume-booking')));
    await tester.pumpAndSettle();
    expect(loc(h.router), startsWith('/janji/baru'));
    expect(find.textContaining('09.00 WIB'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('complaint'))).controller!.text, '');
    await tapConfirm(tester);
    await tester.pumpAndSettle();
    expect(h.patient.calls.last, 'book:dr1:${nine.toIso8601String()}:');
  });

  testWidgets('dua ketukan cepat pada Konfirmasi memanggil book satu kali', (tester) async {
    final patient = FakePatientRepository();
    final gate = Completer<void>();
    patient.bookGate = gate.future;
    final h = await pump(tester, signedIn: true, initial: bookingUrl, patient: patient);
    await tester.tap(slot(nine));
    await tester.pump();
    await tester.scrollUntilVisible(confirmBtn, 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(confirmBtn);
    await tester.tap(confirmBtn);
    await tester.pump();
    await tester.tap(confirmBtn, warnIfMissed: false);
    await tester.pump();
    gate.complete();
    await tester.pumpAndSettle();
    expect(h.patient.calls.where((c) => c.startsWith('book:')).length, 1);
  });

  testWidgets('koneksi putus: pesan, isian tetap, dan sebelum mencoba lagi memeriksa janji yang sudah tersimpan', (tester) async {
    final patient = FakePatientRepository()
      ..bookFailures.add(const AppException('offline', 'Tidak ada koneksi internet.'))
      ..existing = fakeAppointment(id: 'a-saved');
    final h = await pump(tester, signedIn: true, initial: bookingUrl, patient: patient);
    await tester.tap(slot(nine));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('complaint')), 'Batuk');
    await tapConfirm(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('Tidak ada koneksi internet.'), findsOneWidget);
    expect(find.text('Batuk'), findsOneWidget);
    expect(loc(h.router), startsWith('/janji/pilih'));
    expect(patient.calls.where((c) => c == 'find'), isEmpty);

    await tapConfirm(tester);
    await tester.pumpAndSettle();
    // Janji ternyata sudah tercatat: tidak ada book kedua.
    expect(patient.calls.where((c) => c.startsWith('book:')).length, 1);
    expect(patient.calls.where((c) => c == 'find').length, 1);
    expect(loc(h.router), '/janji/selesai/a-saved');
  });

  testWidgets('koneksi putus dan janji belum ada: mencoba lagi memanggil book', (tester) async {
    final patient = FakePatientRepository()..bookFailures.add(const AppException('offline', 'Tidak ada koneksi internet.'));
    final h = await pump(tester, signedIn: true, initial: bookingUrl, patient: patient);
    await tester.tap(slot(nine));
    await tester.pump();
    await tapConfirm(tester);
    await tester.pumpAndSettle();
    await tapConfirm(tester);
    await tester.pumpAndSettle();
    expect(patient.calls.where((c) => c.startsWith('book:')).length, 2);
    expect(patient.calls.where((c) => c == 'find').length, 1);
    expect(loc(h.router), '/janji/selesai/a-new');
  });

  testWidgets('slot_taken memuat ulang slot dan mempertahankan keluhan', (tester) async {
    final patient = FakePatientRepository()..bookFailures.add(businessError('slot_taken'));
    final h = await pump(tester, signedIn: true, initial: bookingUrl, patient: patient);
    await tester.tap(slot(nine));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('complaint')), 'Pusing');
    final loadsBefore = patient.slotLoads;
    await tapConfirm(tester);
    await tester.pumpAndSettle();
    expect(find.text('Jam ini baru saja diambil. Pilih jam lain.'), findsOneWidget);
    expect(patient.slotLoads, loadsBefore + 1);
    expect(find.text('Pusing'), findsOneWidget);
    expect(h.draft.complaint, 'Pusing');
    expect(tester.widget<FilledButton>(find.descendant(of: confirmBtn, matching: find.byType(FilledButton)).first).onPressed, isNull);
  });

  testWidgets('jam tampil WIB walau perangkat di zona lain (UTC+9)', (tester) async {
    final patient = FakePatientRepository();
    final jst = DateTime.parse('2026-12-14T11:00:00+09:00'); // 09.00 WIB
    patient.slots = [Slot(startsAt: jst, endsAt: jst.add(const Duration(minutes: 15)))];
    await pump(tester, signedIn: true, initial: bookingUrl, patient: patient);
    expect(find.text('09.00'), findsOneWidget);
    expect(find.text('11.00'), findsNothing);
    await tester.tap(find.text('09.00'));
    await tester.pump();
    expect(find.textContaining('Senin, 14 Desember 2026, pukul 09.00 WIB'), findsOneWidget);
  });

  group('keluhan tidak bocor antar akun', () {
    Future<Harness> typeAsA(WidgetTester tester) async {
      final h = await pump(tester, snapshot: fakeSnapshot(id: 'A'), initial: bookingUrl);
      await tester.tap(slot(nine));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('complaint')), 'Keluhan milik A');
      expect(h.draft.complaint, 'Keluhan milik A');
      return h;
    }

    testWidgets('sesi berakhir (tamu): keluhan dan pilihan kosong', (tester) async {
      final h = await typeAsA(tester);
      h.auth.snapshot = const AuthSnapshot.guest();
      await h.session.refresh();
      await tester.pumpAndSettle();
      expect(h.draft.complaint, '');
      expect(h.store.values, isEmpty);
    });

    testWidgets('ganti ke akun B: keluhan A tidak muncul di layar janji', (tester) async {
      final h = await typeAsA(tester);
      h.auth.snapshot = fakeSnapshot(id: 'B');
      await h.session.refresh();
      await tester.pumpAndSettle();
      h.router.go(bookingUrl);
      await tester.pumpAndSettle();
      expect(find.text('Keluhan milik A'), findsNothing);
      expect(h.draft.complaint, '');
    });

    testWidgets('Keluar dari layar lengkapi profil mengosongkan keluhan', (tester) async {
      final h = await pump(tester, snapshot: fakeSnapshot(id: 'A', consent: false), initial: '/masuk/lengkapi');
      h.draft.setComplaint('Keluhan milik A');
      h.auth.failWith = businessError('account_in_use');
      await tester.enterText(find.byKey(const Key('name')), 'Budi Santoso');
      await tester.enterText(find.byKey(const Key('phone')), '081234567890');
      await tester.tap(find.byKey(const Key('consent')));
      await tester.tap(find.byKey(const Key('submit')));
      await tester.pumpAndSettle();
      h.auth.failWith = null;
      await tester.tap(find.byKey(const Key('sign-out')));
      await tester.pumpAndSettle();
      expect(h.draft.complaint, '');
    });
  });

  testWidgets('tanpa pilihan dokter: ajakan memilih dokter dulu', (tester) async {
    await pump(tester, signedIn: true, initial: '/janji/baru');
    expect(find.text('Pilih dokter dulu'), findsOneWidget);
  });

  testWidgets('jam pilihan yang sudah tidak ada dikosongkan dengan penjelasan', (tester) async {
    final patient = FakePatientRepository()..slots = [Slot(startsAt: DateTime.utc(2026, 12, 14, 3), endsAt: DateTime.utc(2026, 12, 14, 3, 15))];
    await pump(
      tester,
      signedIn: true,
      initial: '/janji/baru?dokter=dr1&tanggal=2026-12-14&jam=${nine.toIso8601String()}',
      patient: patient,
    );
    expect(find.byKey(const Key('notice')), findsOneWidget);
    expect(find.byKey(const Key('choice-summary')), findsNothing);
  });

  for (final w in [360.0, 1280.0]) {
    testWidgets('tanpa overflow: layar janji lebar $w skala 2.0', (tester) async {
      await pump(tester, signedIn: true, initial: bookingUrl, size: Size(w, 900), textScale: 2.0);
      await tester.scrollUntilVisible(slot(nine), 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(slot(nine));
      await tester.pumpAndSettle();
      await tester.tap(slot(nine));
      await tester.pump();
      for (final k in ['complaint', 'confirm']) {
        await tester.scrollUntilVisible(find.byKey(Key(k)), 200, scrollable: find.byType(Scrollable).first);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
