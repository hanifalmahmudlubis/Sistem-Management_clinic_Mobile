import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/data/auth_repository.dart';
import 'package:klinikku/models/appointment.dart';
import 'package:klinikku/state/booking_draft.dart';
import 'package:klinikku/state/session.dart';

import '../fakes/fake_auth_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime.utc(2026, 12, 11, 3);
  final starts = DateTime.utc(2026, 12, 14, 2);
  final day = DateTime.utc(2026, 12, 14);

  test('pilihan tersimpan ke shared_preferences dan pulih setelah muat ulang; keluhan tidak pernah ditulis', () async {
    SharedPreferences.setMockInitialValues({});
    final a = BookingDraft(clock: () => now);
    a.setComplaint('Nyeri dada rahasia');
    await a.select(doctorId: 'dr1', date: day, startsAt: starts);

    final prefs = await SharedPreferences.getInstance();
    final dump = [for (final k in prefs.getKeys()) '$k=${prefs.get(k)}'].join('|');
    expect(dump, contains('dr1'));
    expect(dump, isNot(contains('rahasia')));
    expect(prefs.getKeys().length, 3);

    final b = BookingDraft(clock: () => now); // aplikasi dimuat ulang
    await b.restore();
    expect(b.doctorId, 'dr1');
    expect(b.date, day);
    expect(b.startsAt, starts);
    expect(b.complaint, '');
  });

  test('clear menghapus memori dan disk', () async {
    SharedPreferences.setMockInitialValues({});
    final a = BookingDraft(clock: () => now);
    await a.select(doctorId: 'dr1', date: day, startsAt: starts);
    a.clear();
    await Future<void>.delayed(Duration.zero);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    final b = BookingDraft(clock: () => now);
    await b.restore();
    expect(b.doctorId, isNull);
  });

  test('jam yang sudah lewat atau data rusak dibuang saat dipulihkan', () async {
    SharedPreferences.setMockInitialValues({
      'booking_draft.doctor': 'dr1',
      'booking_draft.date': '2026-12-14',
      'booking_draft.starts_at': '2026-12-10T02:00:00.000Z',
    });
    final a = BookingDraft(clock: () => now);
    await a.restore();
    expect(a.doctorId, isNull);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);

    SharedPreferences.setMockInitialValues({'booking_draft.doctor': 'dr1', 'booking_draft.date': 'bukan-tanggal', 'booking_draft.starts_at': 'x'});
    final b = BookingDraft(clock: () => now);
    await b.restore();
    expect(b.hasChoice, isFalse);
  });

  group('antrean', () {
    test('nomor 12, sedang 9, menunggu [10, 11, 12]: 2 orang di depan', () {
      final q = QueueView.compute(myNo: 12, currentNo: 9, waitingNos: [10, 11, 12]);
      expect((q.myNo, q.currentNo, q.ahead), (12, 9, 2));
    });
    test('pasien yang dilewati ada di belakang dengan nomor tetap', () {
      expect(QueueView.compute(myNo: 10, currentNo: 13, waitingNos: [11, 12, 10]).ahead, 2);
    });
    test('sedang diperiksa atau belum check-in: tidak ada yang di depan', () {
      expect(QueueView.compute(myNo: 9, currentNo: 9, waitingNos: [10]).ahead, 0);
      expect(QueueView.compute(myNo: null, currentNo: 9, waitingNos: [10]).ahead, 0);
    });
  });

  group('QueueView.compute menurut status', () {
    for (final (status, inQueue, ended) in [
      ('confirmed', false, false),
      ('checked_in', true, false),
      ('in_progress', true, false),
      ('completed', false, true),
      ('cancelled', false, true),
      ('no_show', false, true),
    ]) {
      test(status, () {
        final q = QueueView.compute(myNo: 12, currentNo: 9, waitingNos: [10, 11, 12], status: status);
        expect((q.inQueue, q.ended, q.loaded), (inQueue, ended, true));
        // Hanya yang sudah check-in (menunggu) punya orang di depan.
        expect(q.ahead, status == 'checked_in' ? 2 : 0);
      });
    }
    test('belum dimuat: tanpa angka dan tidak dianggap antrean', () {
      const q = QueueView.unloaded(reconnecting: true);
      expect((q.loaded, q.reconnecting, q.myNo, q.currentNo), (false, true, null, null));
      expect(q.withReconnecting(false).loaded, isFalse);
    });
  });

  group('draf dan akun', () {
    Future<(BookingDraft, FakeAuthRepository, Session)> setup() async {
      SharedPreferences.setMockInitialValues({});
      final auth = FakeAuthRepository()..snapshot = fakeSnapshot(id: 'A');
      final session = Session(auth);
      await session.refresh();
      final d = BookingDraft(clock: () => now)..attach(session);
      return (d, auth, session);
    }

    test('keluar (menjadi tamu) mengosongkan pilihan dan keluhan, termasuk di disk', () async {
      final (d, auth, session) = await setup();
      await d.select(doctorId: 'dr1', date: day, startsAt: starts);
      d.setComplaint('Keluhan A');
      auth.snapshot = const AuthSnapshot.guest();
      await session.refresh();
      expect((d.doctorId, d.complaint), (null, ''));
      await Future<void>.delayed(Duration.zero);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    });

    test('berganti ke akun B mengosongkan keluhan A', () async {
      final (d, auth, session) = await setup();
      d.setComplaint('Keluhan A');
      auth.snapshot = fakeSnapshot(id: 'B');
      await session.refresh();
      expect(d.complaint, '');
    });

    test('tamu memilih lalu masuk: pilihan dipertahankan', () async {
      SharedPreferences.setMockInitialValues({});
      final auth = FakeAuthRepository();
      final session = Session(auth);
      await session.refresh();
      final d = BookingDraft(clock: () => now)..attach(session);
      await d.select(doctorId: 'dr1', date: day, startsAt: starts);
      auth.snapshot = fakeSnapshot(id: 'A');
      await session.refresh();
      expect(d.doctorId, 'dr1');
    });
  });

  test('batas 2 jam dan jumlah ubah jadwal', () {
    final a = Appointment(
      id: 'a', clinicId: 'c', clinicName: 'K', doctorId: 'd', doctorName: 'D',
      startsAt: DateTime.utc(2026, 12, 14, 2), endsAt: DateTime.utc(2026, 12, 14, 2, 15), status: 'confirmed',
    );
    expect(a.beforeCutoff(DateTime.utc(2026, 12, 14, 0)), isTrue); // tepat 2 jam
    expect(a.beforeCutoff(DateTime.utc(2026, 12, 14, 0, 1)), isFalse);
    expect(a.reschedulesLeft, isTrue);
  });
}
