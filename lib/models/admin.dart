import 'partner.dart';

/// Hitungan di tab Ringkasan.
class AdminOverview {
  /// Klinik diajukan + usulan perubahan + dokter yang menunggu pemeriksaan.
  final int waiting;
  final int approved;
  final int suspended;

  /// Laporan penyalahgunaan yang masih terbuka.
  final int openReports;
  const AdminOverview({this.waiting = 0, this.approved = 0, this.suspended = 0, this.openReports = 0});
}

/// Satu baris klinik di daftar admin (tanpa data izin).
class ClinicSummary {
  final String id;
  final String name;
  final String? district;
  final ClinicStatus status;
  final DateTime? licenseExpiresOn;
  const ClinicSummary({
    required this.id,
    required this.name,
    this.district,
    required this.status,
    this.licenseExpiresOn,
  });

  factory ClinicSummary.fromRow(Map<String, dynamic> r) => ClinicSummary(
    id: r['id'] as String,
    name: (r['name'] as String?) ?? 'Klinik tanpa nama',
    district: r['district'] as String?,
    status: parseClinicStatus(r['status']),
    licenseExpiresOn: parseDbDate(r['license_expires_on']),
  );
}

/// Usulan perubahan data yang menunggu keputusan.
class QueueChange {
  final String id;
  final String clinicId;
  final String clinicName;
  const QueueChange({required this.id, required this.clinicId, required this.clinicName});

  factory QueueChange.fromRow(Map<String, dynamic> r) {
    final c = r['clinics'];
    return QueueChange(
      id: r['id'] as String,
      clinicId: r['clinic_id'] as String,
      clinicName: c is Map ? (c['name'] as String?) ?? 'Klinik' : 'Klinik',
    );
  }
}

/// Dokter yang menunggu pemeriksaan.
class QueueDoctor {
  final String id;
  final String name;
  final String clinicName;
  const QueueDoctor({required this.id, required this.name, required this.clinicName});

  factory QueueDoctor.fromRow(Map<String, dynamic> r) {
    final c = r['clinics'];
    return QueueDoctor(
      id: r['id'] as String,
      name: r['name'] as String,
      clinicName: c is Map ? (c['name'] as String?) ?? 'Klinik' : 'Klinik',
    );
  }
}

/// Antrean pemeriksaan: klinik diajukan, usulan perubahan, dan dokter baru.
class AdminQueue {
  final List<ClinicSummary> clinics;
  final List<QueueChange> changes;
  final List<QueueDoctor> doctors;
  const AdminQueue({this.clinics = const [], this.changes = const [], this.doctors = const []});

  bool get isEmpty => clinics.isEmpty && changes.isEmpty && doctors.isEmpty;
}

/// Catatan pemeriksaan yang tersimpan saat klinik disetujui.
class ClinicCheck {
  final String phoneSource;
  final DateTime? checkedAt;
  const ClinicCheck({required this.phoneSource, this.checkedAt});

  factory ClinicCheck.fromRow(Map<String, dynamic> r) => ClinicCheck(
    phoneSource: (r['phone_source'] as String?) ?? '',
    checkedAt: r['checked_at'] == null ? null : DateTime.parse(r['checked_at'] as String),
  );
}

/// Berkas lengkap satu klinik untuk diperiksa. Kontak pemohon hanya dari `clinic_licenses`, tidak dari profil.
class ClinicFile {
  final OwnClinic clinic;
  final ClinicChange? pendingChange;
  final List<StaffDoctor> doctors;
  final ClinicCheck? check;
  const ClinicFile({required this.clinic, this.pendingChange, this.doctors = const [], this.check});

  factory ClinicFile.fromRow(Map<String, dynamic> r) {
    final clinic = OwnClinic.fromRow(r);
    final checks = r['clinic_checks'];
    final check = checks is List ? (checks.isEmpty ? null : checks.first) : checks;
    final docs = r['doctors'];
    return ClinicFile(
      clinic: clinic,
      pendingChange: (clinic.lastChange?.pending ?? false) ? clinic.lastChange : null,
      doctors: [if (docs is List) for (final d in docs) StaffDoctor.fromRow(d as Map<String, dynamic>)],
      check: check is Map<String, dynamic> ? ClinicCheck.fromRow(check) : null,
    );
  }
}

/// Berkas dokter untuk diperiksa, dengan klinik tempatnya bekerja.
class DoctorFile {
  final StaffDoctor doctor;
  final String clinicId;
  final String clinicName;
  const DoctorFile({required this.doctor, required this.clinicId, required this.clinicName});

  factory DoctorFile.fromRow(Map<String, dynamic> r) {
    final c = r['clinics'];
    return DoctorFile(
      doctor: StaffDoctor.fromRow(r),
      clinicId: r['clinic_id'] as String,
      clinicName: c is Map ? (c['name'] as String?) ?? 'Klinik' : 'Klinik',
    );
  }
}

/// Keputusan admin atas klinik yang diajukan (nilai sama dengan `decide_clinic`).
enum ClinicDecision {
  approved('approved'),
  needsRevision('needs_revision'),
  rejected('rejected');

  const ClinicDecision(this.db);
  final String db;
}

/// Empat centang pemeriksaan dan sumber nomor telepon yang diperoleh di luar formulir.
class ClinicChecks {
  final bool license;
  final bool nib;
  final bool sip;
  final bool phone;
  final String phoneSource;
  const ClinicChecks({
    required this.license,
    required this.nib,
    required this.sip,
    required this.phone,
    required this.phoneSource,
  });

  Map<String, Object?> toJson() => {
    'license_ok': license,
    'nib_ok': nib,
    'sip_ok': sip,
    'phone_ok': phone,
    'phone_source': phoneSource,
  };
}

/// Satu baris log tindakan (hanya baca). [clinicName] diisi bila target = clinic dan namanya bisa dicari.
class AuditEntry {
  final int id;
  final String? actorId;
  final String action;
  final String? target;
  final String? targetId;
  final String? clinicName;
  final String? reason;
  final DateTime createdAt;
  const AuditEntry({
    required this.id,
    this.actorId,
    required this.action,
    this.target,
    this.targetId,
    this.clinicName,
    this.reason,
    required this.createdAt,
  });

  factory AuditEntry.fromRow(Map<String, dynamic> r, {Map<String, String> clinicNames = const {}}) => AuditEntry(
    id: (r['id'] as num).toInt(),
    actorId: r['actor_id'] as String?,
    action: r['action'] as String,
    target: r['target'] as String?,
    targetId: r['target_id'] as String?,
    clinicName: r['target'] == 'clinic' ? clinicNames[r['target_id']] : null,
    reason: r['reason'] as String?,
    createdAt: DateTime.parse(r['created_at'] as String),
  );
}

/// Ukuran satu halaman log.
const auditPageSize = 30;
