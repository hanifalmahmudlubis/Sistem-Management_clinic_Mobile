import 'package:klinikku/core/reminders.dart';
import 'package:klinikku/models/appointment.dart';

/// Penjadwal palsu: menyimpan pengingat yang seharusnya terjadwal pada [now].
class FakeReminderScheduler implements ReminderScheduler {
  FakeReminderScheduler({DateTime Function()? clock}) : _clock = clock ?? (() => DateTime.utc(2026, 12, 11, 3));
  final DateTime Function() _clock;
  List<Reminder> scheduled = const [];
  int syncCalls = 0;
  int permissionRequests = 0;

  @override
  bool get supported => true;

  @override
  Future<void> sync(List<Appointment> upcoming) async {
    syncCalls++;
    scheduled = [for (final a in upcoming) ...remindersFor(a, _clock())];
  }

  @override
  Future<void> requestPermissionOnce() async => permissionRequests++;
}
