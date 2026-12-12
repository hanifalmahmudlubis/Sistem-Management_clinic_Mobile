import '../core/wib.dart';
import 'appointment.dart';
import 'clinic.dart' show TimeRange;
import 'clinic_ops.dart' show TimeOffEntry;
import 'partner.dart';
import 'record.dart';

/// Dokter yang sedang masuk. [clinicApproved] false bila klinik tidak terlihat (dibekukan, ditolak, izin habis).
class DoctorProfile {
  final String id;
  final String name;
  final DoctorStatus status;
  final bool clinicApproved;
  const DoctorProfile({required this.id, required this.name, required this.status, required this.clinicApproved});

  /// Hanya dokter approved di klinik approved yang boleh memanggil antrean dan melihat data pasien.
  bool get isActive => status == DoctorStatus.approved && clinicApproved;
}

/// Satu pasien pada antrean dokter hari ini. Tanpa nomor telepon (tidak dibutuhkan dokter).
class QueueEntry {
  final String id;
  final String patientName;
  final DateTime startsAt;
  final String status;
  final int? queueNo;
  final int? queuePos;
  final bool isWalkIn;
  final DateTime? completedAt;
  const QueueEntry({
    required this.id,
    required this.patientName,
    required this.startsAt,
    required this.status,
    this.queueNo,
    this.queuePos,
    this.isWalkIn = false,
    this.completedAt,
  });

  factory QueueEntry.fromRow(Map<String, dynamic> r) => QueueEntry(
    id: r['id'] as String,
    patientName: r['patient_name'] as String,
    startsAt: DateTime.parse(r['starts_at'] as String).toUtc(),
    status: r['status'] as String,
    queueNo: (r['queue_no'] as num?)?.toInt(),
    queuePos: (r['queue_pos'] as num?)?.toInt(),
    isWalkIn: r['is_walk_in'] as bool? ?? false,
    completedAt: r['completed_at'] == null ? null : DateTime.parse(r['completed_at'] as String).toUtc(),
  );
}

/// Antrean dokter hari ini, dipisah menurut tahap.
class DoctorQueue {
  final List<QueueEntry> all;
  const DoctorQueue(this.all);

  QueueEntry? get current => all.where((e) => e.status == 'in_progress').firstOrNull;

  /// Menunggu dipanggil, urut giliran (yang dilewati ada di belakang).
  List<QueueEntry> get waiting {
    final l = all.where((e) => e.status == 'checked_in').toList()
      ..sort((a, b) => (a.queuePos ?? 1 << 30).compareTo(b.queuePos ?? 1 << 30));
    return l;
  }

  List<QueueEntry> get notArrived =>
      all.where((e) => e.status == 'confirmed').toList()..sort((a, b) => a.startsAt.compareTo(b.startsAt));

  List<QueueEntry> get done =>
      all.where((e) => e.status == 'completed').toList()
        ..sort((a, b) => (a.queueNo ?? 1 << 30).compareTo(b.queueNo ?? 1 << 30));
}

/// Jendela akses data pasien (aturan server): dari pembuatan janji sampai 24 jam sesudah selesai; tertutup bila batal.
bool patientWindowOpen(String status, DateTime? completedAt, DateTime now) =>
    status == 'confirmed' ||
    status == 'checked_in' ||
    status == 'in_progress' ||
    (status == 'completed' && completedAt != null && completedAt.isAfter(now.subtract(const Duration(hours: 24))));

/// Data pasien yang dibaca dokter. [windowOpen] false: jendela tertutup, tidak ada data yang diminta atau ditampilkan.
class PatientView {
  final QueueEntry appointment;
  final bool windowOpen;
  final String? complaint;
  final HealthProfile? health;
  const PatientView({required this.appointment, required this.windowOpen, this.complaint, this.health});
}

/// Umur penuh (tahun) pada [now] menurut tanggal WIB; null bila tanggal lahir tidak diketahui.
int? ageYears(DateTime? birthDate, DateTime now) {
  if (birthDate == null) return null;
  final today = wibDay(now);
  var age = today.year - birthDate.year;
  if (today.month < birthDate.month || (today.month == birthDate.month && today.day < birthDate.day)) {
    age--;
  }
  return age < 0 ? null : age;
}

/// Batas isian rekam medis (sama dengan aturan server).
const recordTextMax = 4000;
const rxMax = 30;
const rxNameMax = 200;
const rxDoseMax = 200;
const rxInstructionsMax = 500;

/// Isian rekam medis. Hanya hidup di memori layar; tidak pernah disimpan ke perangkat.
class RecordDraft {
  final String subjective;
  final String objective;
  final String assessment;
  final String plan;
  final String patientNote;
  final List<PrescriptionLine> prescriptions;
  const RecordDraft({
    this.subjective = '',
    this.objective = '',
    this.assessment = '',
    this.plan = '',
    this.patientNote = '',
    this.prescriptions = const [],
  });

  /// Muatan `submit_record`: kunci persis seperti server; isian kosong dibuang; baris resep tanpa nama diabaikan.
  Map<String, Object?> toPayload() {
    String? t(String v) => v.trim().isEmpty ? null : v.trim();
    return {
      if (t(subjective) != null) 'subjective': t(subjective),
      if (t(objective) != null) 'objective': t(objective),
      'assessment': assessment.trim(),
      if (t(plan) != null) 'plan': t(plan),
      if (t(patientNote) != null) 'patient_note': t(patientNote),
      'prescriptions': [
        for (final p in prescriptions)
          if (p.name.trim().isNotEmpty)
            {
              'name': p.name.trim(),
              if (p.dose.trim().isNotEmpty) 'dose': p.dose.trim(),
              if (p.instructions.trim().isNotEmpty) 'instructions': p.instructions.trim(),
            },
      ],
    };
  }
}

/// Jadwal praktik dokter sendiri (hanya baca).
class DoctorSchedule {
  final Map<int, List<TimeRange>> sessions;
  final List<TimeOffEntry> timeOff;
  const DoctorSchedule({this.sessions = const {}, this.timeOff = const []});
}
