import 'clinic.dart' show OpeningHours, TimeRange;

/// Status pendaftaran klinik (sama dengan `clinics.status`).
enum ClinicStatus { draft, submitted, needsRevision, approved, rejected, suspended }

ClinicStatus parseClinicStatus(Object? v) => switch (v) {
  'submitted' => ClinicStatus.submitted,
  'needs_revision' => ClinicStatus.needsRevision,
  'approved' => ClinicStatus.approved,
  'rejected' => ClinicStatus.rejected,
  'suspended' => ClinicStatus.suspended,
  _ => ClinicStatus.draft,
};

extension ClinicStatusX on ClinicStatus {
  /// Draf masih bisa diisi dan diajukan.
  bool get editable => this == ClinicStatus.draft || this == ClinicStatus.needsRevision;
}

/// Tanggal `YYYY-MM-DD` dari database -> DateTime (UTC tengah malam, hanya tanggalnya yang dipakai).
DateTime? parseDbDate(Object? v) {
  if (v is! String || v.length < 10) return null;
  return DateTime.tryParse('${v.substring(0, 10)}T00:00:00Z');
}

/// DateTime -> `YYYY-MM-DD` untuk database.
String dbDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Data izin dan kontak (hanya pemilik klinik dan admin).
class LicenseInfo {
  final String? licenseNo;
  final String? nib;
  final String? pjName;
  final String? pjSip;
  final DateTime? pjSipExpiresOn;
  final String? contactName;
  final String? contactPhone;
  final bool declared;
  const LicenseInfo({
    this.licenseNo,
    this.nib,
    this.pjName,
    this.pjSip,
    this.pjSipExpiresOn,
    this.contactName,
    this.contactPhone,
    this.declared = false,
  });

  factory LicenseInfo.fromRow(Map<String, dynamic>? r) => r == null
      ? const LicenseInfo()
      : LicenseInfo(
          licenseNo: r['license_no'] as String?,
          nib: r['nib'] as String?,
          pjName: r['pj_name'] as String?,
          pjSip: r['pj_sip'] as String?,
          pjSipExpiresOn: parseDbDate(r['pj_sip_expires_on']),
          contactName: r['contact_name'] as String?,
          contactPhone: r['contact_phone'] as String?,
          declared: r['declared_at'] != null,
        );
}

/// Usulan perubahan data terverifikasi.
class ClinicChange {
  final String id;
  final Map<String, dynamic> payload;
  final String status; // pending | approved | rejected
  final String? reason;
  const ClinicChange({required this.id, required this.payload, required this.status, this.reason});

  bool get pending => status == 'pending';

  factory ClinicChange.fromRow(Map<String, dynamic> r) => ClinicChange(
    id: r['id'] as String,
    payload: Map<String, dynamic>.from(r['payload'] as Map? ?? const {}),
    status: r['status'] as String,
    reason: r['reason'] as String?,
  );
}

/// Klinik milik akun yang sedang masuk (draf sampai sudah berjalan).
class OwnClinic {
  final String id;
  final ClinicStatus status;
  final String? statusReason;
  final String? name;
  final String? kind;
  final String? address;
  final String? district;
  final String? phone;
  final String? description;
  final double? lat;
  final double? lng;
  final OpeningHours openingHours;
  final DateTime? licenseExpiresOn;
  final LicenseInfo license;
  final ClinicChange? lastChange;

  const OwnClinic({
    required this.id,
    required this.status,
    this.statusReason,
    this.name,
    this.kind,
    this.address,
    this.district,
    this.phone,
    this.description,
    this.lat,
    this.lng,
    this.openingHours = const OpeningHours({}),
    this.licenseExpiresOn,
    this.license = const LicenseInfo(),
    this.lastChange,
  });

  factory OwnClinic.fromRow(Map<String, dynamic> r) {
    final lic = r['clinic_licenses'];
    final changes = r['clinic_changes'];
    return OwnClinic(
      id: r['id'] as String,
      status: parseClinicStatus(r['status']),
      statusReason: r['status_reason'] as String?,
      name: r['name'] as String?,
      kind: r['kind'] as String?,
      address: r['address'] as String?,
      district: r['district'] as String?,
      phone: r['phone'] as String?,
      description: r['description'] as String?,
      lat: (r['lat'] as num?)?.toDouble(),
      lng: (r['lng'] as num?)?.toDouble(),
      openingHours: OpeningHours.fromJson(r['opening_hours']),
      licenseExpiresOn: parseDbDate(r['license_expires_on']),
      license: LicenseInfo.fromRow(
        lic is List ? (lic.isEmpty ? null : lic.first as Map<String, dynamic>) : lic as Map<String, dynamic>?,
      ),
      lastChange: changes is List && changes.isNotEmpty
          ? ClinicChange.fromRow(changes.first as Map<String, dynamic>)
          : null,
    );
  }
}

enum DoctorStatus { pending, approved, rejected, inactive }

DoctorStatus parseDoctorStatus(Object? v) => switch (v) {
  'approved' => DoctorStatus.approved,
  'rejected' => DoctorStatus.rejected,
  'inactive' => DoctorStatus.inactive,
  _ => DoctorStatus.pending,
};

/// Dokter dilihat dari sisi klinik (termasuk SIP dan email undangan).
class StaffDoctor {
  final String id;
  final String name;
  final int specialtyId;
  final String specialty;
  final int fee;
  final int slotMinutes;
  final String? bio;
  final DoctorStatus status;
  final String? statusReason;
  final String? email;
  final String? sip;
  final DateTime? sipExpiresOn;

  const StaffDoctor({
    required this.id,
    required this.name,
    required this.specialtyId,
    this.specialty = '',
    this.fee = 0,
    this.slotMinutes = 15,
    this.bio,
    this.status = DoctorStatus.pending,
    this.statusReason,
    this.email,
    this.sip,
    this.sipExpiresOn,
  });

  factory StaffDoctor.fromRow(Map<String, dynamic> r) {
    final spec = r['specialties'];
    final licRaw = r['doctor_licenses'];
    final lic = licRaw is List ? (licRaw.isEmpty ? null : licRaw.first as Map) : licRaw as Map?;
    return StaffDoctor(
      id: r['id'] as String,
      name: r['name'] as String,
      specialtyId: (r['specialty_id'] as num).toInt(),
      specialty: spec is Map ? '${spec['name']}' : '',
      fee: (r['fee'] as num?)?.toInt() ?? 0,
      slotMinutes: (r['slot_minutes'] as num?)?.toInt() ?? 15,
      bio: r['bio'] as String?,
      status: parseDoctorStatus(r['status']),
      statusReason: r['status_reason'] as String?,
      email: lic?['email'] as String?,
      sip: lic?['sip'] as String?,
      sipExpiresOn: parseDbDate(lic?['sip_expires_on']),
    );
  }
}

/// Jadwal mingguan: hari ISO (1 = Senin) -> rentang jam WIB.
typedef WeeklyHours = Map<int, List<TimeRange>>;
