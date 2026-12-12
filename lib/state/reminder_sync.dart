import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/reminders.dart';
import '../data/patient_repository.dart';
import '../models/account.dart';
import 'session.dart';

/// Menjaga pengingat perangkat selaras dengan janji pasien: saat aplikasi dibuka (sudah masuk), setelah
/// booking/ubah jadwal/batal, saat server melaporkan perubahan janji, dan dibatalkan semua saat keluar.
class ReminderSync {
  ReminderSync({required PatientRepository patient, required ReminderScheduler scheduler})
    : _patient = patient,
      _scheduler = scheduler;

  final PatientRepository _patient;
  final ReminderScheduler _scheduler;
  Session? _session;
  StreamSubscription<void>? _changes;
  bool _active = false;
  bool _guestCleared = false;
  bool _running = false;
  bool _again = false;
  bool _disposed = false;

  bool get supported => _scheduler.supported;

  void attach(Session session) {
    _session = session..addListener(_onSession);
    _onSession();
  }

  bool _isPatient(Session s) => s.stage == SessionStage.ready && s.role == Role.user && !s.viaPassword;

  void _onSession() {
    final s = _session;
    if (s == null || _disposed) return;
    if (_isPatient(s)) {
      _guestCleared = false;
      if (_active) return;
      _active = true;
      _changes = _patient.watchMyAppointments().listen((_) => refresh(), onError: (_) {});
      refresh();
    } else if (s.stage == SessionStage.guest) {
      _active = false;
      _changes?.cancel();
      _changes = null;
      // Keluar (atau sesi kedaluwarsa): batalkan semua pengingat akun sebelumnya, sekali per keadaan tamu.
      if (!_guestCleared) {
        _guestCleared = true;
        unawaited(_scheduler.sync(const []));
      }
    }
  }

  /// Memuat janji mendatang lalu menyelaraskan jadwal. Panggilan yang tumpang tindih digabung.
  Future<void> refresh() async {
    if (_disposed) return;
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    try {
      do {
        _again = false;
        try {
          final all = await _patient.myAppointments();
          if (_disposed) return;
          await _scheduler.sync([for (final a in all) if (a.status == 'confirmed' || a.status == 'checked_in') a]);
        } catch (e) {
          // Gagal memuat (mis. offline): jadwal terakhir dipertahankan.
          debugPrint('Sinkron pengingat dilewati: ${e.runtimeType}');
        }
      } while (_again && !_disposed);
    } finally {
      _running = false;
    }
  }

  /// Setelah booking berhasil: izin notifikasi diminta (sekali seumur pemasangan), lalu jadwal diselaraskan.
  Future<void> afterBooking() async {
    await _scheduler.requestPermissionOnce();
    await refresh();
  }

  void dispose() {
    _disposed = true;
    _session?.removeListener(_onSession);
    _changes?.cancel();
  }
}
