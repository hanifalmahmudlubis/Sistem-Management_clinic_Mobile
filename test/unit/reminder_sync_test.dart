import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/errors.dart';
import 'package:klinikku/data/auth_repository.dart';
import 'package:klinikku/state/reminder_sync.dart';
import 'package:klinikku/state/session.dart';

import '../fakes/fake_auth_repository.dart';
import '../fakes/fake_patient_repository.dart';
import '../fakes/fake_reminder_scheduler.dart';

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  final friday = DateTime.utc(2026, 12, 18, 3);

  late FakeAuthRepository auth;
  late FakePatientRepository patient;
  late FakeReminderScheduler scheduler;
  late Session session;
  late ReminderSync sync;

  setUp(() {
    auth = FakeAuthRepository();
    patient = FakePatientRepository()
      ..appointments = [
        fakeAppointment(id: 'a1', startsAt: friday),
        fakeAppointment(id: 'a2', startsAt: friday, status: 'cancelled'),
        fakeAppointment(id: 'a3', startsAt: friday, status: 'completed'),
      ];
    scheduler = FakeReminderScheduler();
    session = Session(auth);
    sync = ReminderSync(patient: patient, scheduler: scheduler);
  });

  tearDown(() {
    sync.dispose();
    session.dispose();
  });

  test('tamu: tidak menjadwalkan apa pun dan tidak meminta izin saat aplikasi dibuka', () async {
    sync.attach(session);
    await settle();
    expect(scheduler.scheduled, isEmpty);
    expect(scheduler.permissionRequests, 0);
  });

  test('masuk: hanya janji confirmed/checked_in dijadwalkan; keluar membatalkan semuanya', () async {
    sync.attach(session);
    auth.snapshot = fakeSnapshot();
    await session.refresh();
    await settle();
    expect(scheduler.scheduled.map((r) => r.appointmentId).toSet(), {'a1'});
    expect(scheduler.scheduled, hasLength(2));
    expect(scheduler.permissionRequests, 0);

    auth.snapshot = const AuthSnapshot.guest();
    await session.refresh();
    await settle();
    expect(scheduler.scheduled, isEmpty);
  });

  test('peristiwa realtime perubahan janji menyelaraskan ulang (batal -> pengingat hilang)', () async {
    auth.snapshot = fakeSnapshot();
    sync.attach(session);
    await session.refresh();
    await settle();
    expect(scheduler.scheduled, hasLength(2));
    patient.appointments = [fakeAppointment(id: 'a1', startsAt: friday, status: 'cancelled')];
    patient.appointmentChanges.add(null);
    await settle();
    expect(scheduler.scheduled, isEmpty);
  });

  test('ubah jadwal: id pengingat sama sehingga jadwal lama tertimpa, bukan menumpuk', () async {
    auth.snapshot = fakeSnapshot();
    sync.attach(session);
    await session.refresh();
    await settle();
    final before = scheduler.scheduled.map((r) => r.id).toSet();
    patient.appointments = [fakeAppointment(id: 'a1', startsAt: friday.add(const Duration(days: 1)))];
    await sync.refresh();
    expect(scheduler.scheduled.map((r) => r.id).toSet(), before);
    expect(scheduler.scheduled.first.at, DateTime.utc(2026, 12, 18, 11)); // Jumat 18.00 WIB untuk janji Sabtu
  });

  test('afterBooking meminta izin lalu menyelaraskan; galat memuat tidak melempar', () async {
    auth.snapshot = fakeSnapshot();
    sync.attach(session);
    await session.refresh();
    await settle();
    await sync.afterBooking();
    expect(scheduler.permissionRequests, 1);
    final calls = scheduler.syncCalls;
    patient.appointmentsError = const AppException('offline', 'x');
    await sync.refresh();
    expect(scheduler.syncCalls, calls, reason: 'jadwal terakhir dipertahankan saat gagal memuat');
  });
}
