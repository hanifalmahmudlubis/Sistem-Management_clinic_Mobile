import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/reminders.dart';

import '../fakes/fake_patient_repository.dart';
import '../fakes/fake_reminder_scheduler.dart';

void main() {
  // Jumat 18 Desember 2026 10.00 WIB.
  final friday10 = DateTime.utc(2026, 12, 18, 3, 0);
  final early = DateTime.utc(2026, 12, 11, 3, 0);

  group('remindersFor', () {
    test('janji Jumat 10.00 WIB: Kamis 18.00 dan Jumat 08.00 WIB', () {
      final r = remindersFor(fakeAppointment(startsAt: friday10), early);
      expect(r.map((x) => x.at).toList(), [DateTime.utc(2026, 12, 17, 11, 0), DateTime.utc(2026, 12, 18, 1, 0)]);
    });

    test('teks: tanpa keluhan, spesialis, atau diagnosis', () {
      final r = remindersFor(fakeAppointment(startsAt: friday10), early);
      expect(r[0].body, 'Janji dengan dr. Ani Lubis besok pukul 10.00. Cek status di aplikasi sebelum berangkat.');
      expect(r[1].body, 'Janji dengan dr. Ani Lubis 2 jam lagi, pukul 10.00. Cek status di aplikasi sebelum berangkat.');
      for (final x in r) {
        final all = '${x.title} ${x.body}'.toLowerCase();
        for (final banned in ['keluhan', 'umum', 'diagnosis', 'spesialis', 'klinik sehat']) {
          expect(all.contains(banned), isFalse, reason: banned);
        }
      }
    });

    test('waktu yang sudah lewat tidak dijadwalkan', () {
      // Kamis 19.00 WIB: pengingat D-1 sudah lewat.
      final r = remindersFor(fakeAppointment(startsAt: friday10), DateTime.utc(2026, 12, 17, 12, 0));
      expect(r.map((x) => x.at).toList(), [DateTime.utc(2026, 12, 18, 1, 0)]);
      // Jumat 09.00 WIB: dua-duanya lewat.
      expect(remindersFor(fakeAppointment(startsAt: friday10), DateTime.utc(2026, 12, 18, 2, 0)), isEmpty);
      // Tepat pada waktunya dianggap lewat (tidak ada pengingat di masa lalu).
      expect(remindersFor(fakeAppointment(startsAt: friday10), DateTime.utc(2026, 12, 18, 1, 0)), isEmpty);
    });

    test('hanya status confirmed dan checked_in', () {
      for (final s in ['cancelled', 'completed', 'no_show', 'in_progress']) {
        expect(remindersFor(fakeAppointment(startsAt: friday10, status: s), early), isEmpty, reason: s);
      }
      expect(remindersFor(fakeAppointment(startsAt: friday10, status: 'checked_in'), early), hasLength(2));
    });

    test('janji pukul 00.30 WIB: D-1 tetap pukul 18.00 hari sebelumnya menurut WIB', () {
      // Sabtu 19 Des 00.30 WIB = Jumat 18 Des 17.30 UTC.
      final r = remindersFor(fakeAppointment(startsAt: DateTime.utc(2026, 12, 18, 17, 30)), early);
      expect(r.first.at, DateTime.utc(2026, 12, 18, 11, 0)); // Jumat 18.00 WIB
      expect(r.first.body, contains('besok pukul 00.30'));
    });

    test('id stabil dan berbeda untuk tiap pengingat dan tiap janji', () {
      final a1 = remindersFor(fakeAppointment(id: 'a1', startsAt: friday10), early);
      final again = remindersFor(fakeAppointment(id: 'a1', startsAt: friday10.add(const Duration(days: 1))), early);
      expect(a1.map((x) => x.id), again.map((x) => x.id), reason: 'ubah jadwal menimpa pengingat lama');
      final ids = <int>{};
      for (var i = 0; i < 500; i++) {
        for (final x in remindersFor(fakeAppointment(id: '3f2b1c0e-0000-4000-8000-${i.toString().padLeft(12, '0')}', startsAt: friday10), early)) {
          expect(x.id, inInclusiveRange(0, 0x7fffffff));
          expect(ids.add(x.id), isTrue, reason: 'id kembar');
        }
      }
    });
  });

  group('FakeReminderScheduler', () {
    test('sync mengganti seluruh jadwal dan membatalkan yang lama', () async {
      final s = FakeReminderScheduler();
      await s.sync([fakeAppointment(id: 'a1', startsAt: friday10)]);
      expect(s.scheduled, hasLength(2));
      await s.sync([]);
      expect(s.scheduled, isEmpty);
    });
  });
}
