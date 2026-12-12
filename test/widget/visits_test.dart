import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/errors.dart';
import 'package:klinikku/models/appointment.dart';

import '../fakes/browse_harness.dart';
import '../fakes/fake_patient_repository.dart';

// testNow = Jumat 11 Des 2026 10.00 WIB (03.00 UTC).
final laterToday = DateTime.utc(2026, 12, 11, 9); // 16.00 WIB, hari yang sama
final soon = testNow.add(const Duration(hours: 1));
final exactlyTwoHours = testNow.add(const Duration(hours: 2));
final nextMonday = DateTime.utc(2026, 12, 14, 2);

/// Mengirim keadaan antrean: satu pump mengantar event, satu lagi membangun ulang.
Future<void> emit(WidgetTester t, FakePatientRepository r, QueueView v) async {
  r.queue.add(v);
  await t.pump();
  await t.pump();
}

Finder btn(String key) => find.byKey(Key(key));
bool enabled(WidgetTester t, String key) => t.widget<ButtonStyleButton>(btn(key)).onPressed != null;

Future<FakePatientRepository> open(WidgetTester tester, Appointment a, {String? initial, Size size = const Size(400, 1400), double scale = 1.0, FakePatientRepository? patient}) async {
  final repo = patient ?? FakePatientRepository();
  repo.appointments = [a];
  await pump(tester, signedIn: true, initial: initial ?? '/janji/${a.id}', patient: repo, size: size, textScale: scale);
  return repo;
}

void main() {
  testWidgets('antrean nomor 12, sedang 9, menunggu [10, 11, 12]: 2 orang lagi sebelum Anda', (tester) async {
    final repo = await open(tester, fakeAppointment(startsAt: laterToday, status: 'checked_in', queueNo: 12));
    await emit(tester, repo, QueueView.compute(myNo: 12, currentNo: 9, waitingNos: [10, 11, 12]));
    expect(find.text('Nomor Anda: 12'), findsOneWidget);
    expect(find.text('Sedang dilayani: 9'), findsOneWidget);
    expect(find.text('2 orang lagi sebelum Anda'), findsOneWidget);

    await emit(tester, repo, QueueView.compute(myNo: 12, currentNo: 11, waitingNos: [12]));
    expect(find.text('Anda yang berikutnya.'), findsOneWidget);
  });

  testWidgets('realtime putus: "Menyambung kembali" tampil dengan data terakhir, hilang saat tersambung', (tester) async {
    final repo = await open(tester, fakeAppointment(startsAt: laterToday, status: 'checked_in', queueNo: 12));
    final live = QueueView.compute(myNo: 12, currentNo: 9, waitingNos: [10, 11, 12]);
    await emit(tester, repo, live);
    await emit(tester, repo, live.withReconnecting(true));
    expect(find.text('Menyambung kembali'), findsOneWidget);
    expect(find.text('2 orang lagi sebelum Anda'), findsOneWidget);
    // Dimuat ulang saat tersambung kembali.
    await emit(tester, repo, QueueView.compute(myNo: 12, currentNo: 10, waitingNos: [11, 12]));
    expect(find.text('Menyambung kembali'), findsNothing);
    expect(find.text('1 orang lagi sebelum Anda'), findsOneWidget);
  });

  testWidgets('belum check-in: nomor muncul setelah check-in; janji hari lain tidak menampilkan antrean', (tester) async {
    final repo = await open(tester, fakeAppointment(startsAt: laterToday));
    await emit(tester, repo, const QueueView(currentNo: 3, status: 'confirmed'));
    expect(find.textContaining('setelah check-in'), findsOneWidget);
    expect(find.text('Sedang dilayani: 3'), findsOneWidget);
  });

  testWidgets('kunjungan berakhir: pesan netral, bukan "Anda yang berikutnya"; janji dimuat ulang', (tester) async {
    final repo = await open(tester, fakeAppointment(startsAt: laterToday, status: 'checked_in', queueNo: 12));
    await emit(tester, repo, QueueView.compute(myNo: 12, currentNo: 11, waitingNos: [12]));
    expect(find.text('Anda yang berikutnya.'), findsOneWidget);
    // Server menyelesaikan kunjungan: janji berubah status; antrean menampilkan pesan netral dan layar memuat ulang.
    repo.appointments = [fakeAppointment(startsAt: laterToday, status: 'completed', queueNo: 12)];
    await emit(tester, repo, QueueView.compute(myNo: 12, currentNo: null, waitingNos: [], status: 'completed'));
    await tester.pumpAndSettle();
    expect(find.text('Selesai'), findsOneWidget); // status di rincian janji ikut berubah
    expect(find.text('Anda yang berikutnya.'), findsNothing);
    expect(find.text('Kunjungan selesai.'), findsOneWidget);
    expect(find.byKey(const Key('reschedule')), findsNothing);
  });

  for (final (status, text) in [('cancelled', 'Janji dibatalkan.'), ('no_show', 'Ditandai tidak hadir.')]) {
    testWidgets('antrean untuk status $status menampilkan "$text"', (tester) async {
      final repo = await open(tester, fakeAppointment(startsAt: laterToday, status: 'checked_in', queueNo: 12));
      await emit(tester, repo, QueueView.compute(myNo: 12, currentNo: 9, waitingNos: [12], status: status));
      expect(find.text(text), findsOneWidget);
      expect(find.byKey(const Key('queue-ahead')), findsNothing);
    });
  }

  testWidgets('belum check-in dan belum ada yang dipanggil: tanpa teks "Belum ada yang dipanggil"', (tester) async {
    final repo = await open(tester, fakeAppointment(startsAt: laterToday));
    await emit(tester, repo, QueueView.compute(myNo: null, currentNo: null, waitingNos: [1], status: 'confirmed'));
    expect(find.textContaining('setelah check-in'), findsOneWidget);
    expect(find.text('Belum ada yang dipanggil.'), findsNothing);
  });

  testWidgets('realtime tidak pernah tersambung: hanya "Menyambung kembali", tanpa teks antrean palsu', (tester) async {
    final repo = await open(tester, fakeAppointment(startsAt: laterToday, status: 'checked_in', queueNo: 12));
    await emit(tester, repo, const QueueView.unloaded(reconnecting: true));
    expect(find.text('Menyambung kembali'), findsOneWidget);
    expect(find.byKey(const Key('queue-mine')), findsNothing);
    expect(find.byKey(const Key('queue-current')), findsNothing);
    expect(find.byKey(const Key('queue-wait-checkin')), findsNothing);
    expect(find.byKey(const Key('queue-error')), findsNothing);
  });

  testWidgets('janji hari lain: tanpa kartu antrean', (tester) async {
    final repo = await open(tester, fakeAppointment(startsAt: nextMonday));
    expect(find.text('Antrean hari ini'), findsNothing);
    expect(repo.queueListens, 0);
  });

  testWidgets('kurang dari 2 jam: Ubah jadwal dan Batalkan mati dengan penjelasan', (tester) async {
    await open(tester, fakeAppointment(startsAt: soon));
    expect(enabled(tester, 'reschedule'), isFalse);
    expect(enabled(tester, 'cancel'), isFalse);
    expect(find.textContaining('Kurang dari 2 jam'), findsOneWidget);
  });

  testWidgets('tepat 2 jam: tombol masih aktif', (tester) async {
    await open(tester, fakeAppointment(startsAt: exactlyTwoHours));
    expect(enabled(tester, 'reschedule'), isTrue);
    expect(enabled(tester, 'cancel'), isTrue);
    expect(find.byKey(const Key('cutoff-note')), findsNothing);
  });

  testWidgets('sudah diubah 2 kali: Ubah jadwal mati dengan penjelasan, Batalkan tetap aktif', (tester) async {
    await open(tester, fakeAppointment(startsAt: nextMonday, rescheduleCount: 2));
    expect(enabled(tester, 'reschedule'), isFalse);
    expect(enabled(tester, 'cancel'), isTrue);
    expect(find.byKey(const Key('limit-note')), findsOneWidget);
  });

  testWidgets('server menolak too_late (jam perangkat meleset): pesan server tampil', (tester) async {
    final repo = FakePatientRepository()..cancelError = businessError('too_late');
    await open(tester, fakeAppointment(startsAt: nextMonday), patient: repo);
    await tester.tap(btn('cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya, batalkan'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('cancel:a1'));
    expect(find.text('Janji hanya bisa dibatalkan atau diubah paling lambat 2 jam sebelum mulai.'), findsOneWidget);
  });

  testWidgets('batalkan: konfirmasi dulu; "Tidak" tidak memanggil server; "Ya" membatalkan', (tester) async {
    final repo = await open(tester, fakeAppointment(startsAt: nextMonday));
    await tester.tap(btn('cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tidak'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.startsWith('cancel')), isEmpty);
    await tester.tap(btn('cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya, batalkan'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.startsWith('cancel')), ['cancel:a1']);
  });

  testWidgets('ubah jadwal: pilih jam baru, simpan, slot_taken memuat ulang', (tester) async {
    final repo = FakePatientRepository()..rescheduleError = businessError('slot_taken');
    await pump(tester, signedIn: true, initial: '/janji/a1', patient: repo..appointments = [fakeAppointment(startsAt: nextMonday)]);
    await tester.tap(btn('reschedule'));
    await tester.pumpAndSettle();
    expect(find.text('Simpan jadwal baru'), findsOneWidget);
    final slot = find.byKey(Key('slot-${DateTime.utc(2026, 12, 14, 3).toIso8601String()}'));
    await tester.tap(slot);
    await tester.pump();
    final loads = repo.slotLoads;
    await tester.tap(btn('save-reschedule'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.startsWith('reschedule')).last, 'reschedule:a1:${DateTime.utc(2026, 12, 14, 3).toIso8601String()}');
    expect(find.text('Jam ini baru saja diambil. Pilih jam lain.'), findsOneWidget);
    expect(repo.slotLoads, loads + 1);
    expect(tester.widget<FilledButton>(find.descendant(of: btn('save-reschedule'), matching: find.byType(FilledButton))).onPressed, isNull);

    repo.rescheduleError = null;
    await tester.tap(slot);
    await tester.pump();
    await tester.tap(btn('save-reschedule'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.startsWith('reschedule')).length, 2);
    expect(find.text('Simpan jadwal baru'), findsNothing); // kembali ke rincian janji
    expect(find.byKey(const Key('visit-time')), findsOneWidget);
  });

  testWidgets('daftar janji: akan datang dan sebelumnya, ketuk membuka rincian', (tester) async {
    final repo = FakePatientRepository()
      ..appointments = [
        fakeAppointment(id: 'a1', startsAt: nextMonday),
        fakeAppointment(id: 'a2', startsAt: DateTime.utc(2026, 12, 1, 2), status: 'completed'),
      ];
    await pump(tester, signedIn: true, initial: '/janji', patient: repo);
    expect(find.text('Akan datang'), findsOneWidget);
    expect(find.text('Sebelumnya'), findsOneWidget);
    expect(find.text('Terjadwal'), findsOneWidget);
    expect(find.text('Selesai'), findsOneWidget);
    expect(find.textContaining('09.00 WIB'), findsWidgets);
    await tester.tap(find.text('Terjadwal'));
    await tester.pumpAndSettle();
    expect(find.text('Detail janji'), findsOneWidget);
    expect(find.byKey(const Key('visit-time')), findsOneWidget);
  });

  testWidgets('daftar janji kosong', (tester) async {
    await pump(tester, signedIn: true, initial: '/janji');
    expect(find.text('Belum ada janji'), findsOneWidget);
  });

  for (final w in [360.0, 1280.0]) {
    testWidgets('tanpa overflow: rincian janji lebar $w skala 2.0', (tester) async {
      final repo = await open(tester, fakeAppointment(startsAt: laterToday, status: 'checked_in', queueNo: 12), size: Size(w, 900), scale: 2.0);
      // Daftar malas: kartu antrean baru terbangun (dan mendengarkan) setelah digulir ke sana.
      await tester.scrollUntilVisible(find.text('Antrean hari ini'), 200, scrollable: find.byType(Scrollable).first);
      await emit(tester, repo, QueueView.compute(myNo: 12, currentNo: 9, waitingNos: [10, 11, 12]).withReconnecting(true));
      for (final k in ['booking-code', 'queue-ahead']) {
        await tester.scrollUntilVisible(btn(k), 200, scrollable: find.byType(Scrollable).first);
      }
      expect(tester.takeException(), isNull);
    });
    testWidgets('tanpa overflow: rincian janji (bisa diubah) lebar $w skala 2.0', (tester) async {
      await open(tester, fakeAppointment(startsAt: nextMonday), size: Size(w, 900), scale: 2.0);
      for (final k in ['reschedule', 'cancel']) {
        await tester.scrollUntilVisible(btn(k), 200, scrollable: find.byType(Scrollable).first);
      }
      expect(tester.takeException(), isNull);
    });
    testWidgets('tanpa overflow: daftar dan ubah jadwal lebar $w skala 2.0', (tester) async {
      final repo = FakePatientRepository()..appointments = [fakeAppointment(startsAt: nextMonday), fakeAppointment(id: 'a2', status: 'cancelled')];
      await pump(tester, signedIn: true, initial: '/janji', patient: repo, size: Size(w, 900), textScale: 2.0);
      await tester.scrollUntilVisible(find.text('Sebelumnya'), 200, scrollable: find.byType(Scrollable).first);
      expect(tester.takeException(), isNull);
      await pump(tester, signedIn: true, initial: '/janji/a1/ubah', patient: repo, size: Size(w, 900), textScale: 2.0);
      await tester.scrollUntilVisible(btn('save-reschedule'), 200, scrollable: find.byType(Scrollable).first);
      expect(tester.takeException(), isNull);
    });
  }
}
