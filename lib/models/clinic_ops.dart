/// Janji dilihat dari sisi klinik: hanya nama, telepon, jam, dan status. Data klinis pasien tidak ada di sini
/// (database memang tidak memberikannya kepada klinik).
class ClinicAppointment {
  final String id;
  final String doctorId;
  final String doctorName;
  final String patientName;
  final String? patientPhone;
  final DateTime startsAt;
  final DateTime endsAt;
  final String status; // confirmed | checked_in | in_progress | completed | cancelled | no_show
  final bool isWalkIn;
  final int? queueNo;
  final String? cancelReason;
  const ClinicAppointment({
    required this.id,
    required this.doctorId,
    this.doctorName = 'Dokter',
    required this.patientName,
    this.patientPhone,
    required this.startsAt,
    required this.endsAt,
    required this.status,
    this.isWalkIn = false,
    this.queueNo,
    this.cancelReason,
  });

  factory ClinicAppointment.fromRow(Map<String, dynamic> r) {
    final doctor = r['doctors'];
    return ClinicAppointment(
      id: r['id'] as String,
      doctorId: r['doctor_id'] as String,
      doctorName: doctor is Map ? '${doctor['name']}' : 'Dokter',
      patientName: r['patient_name'] as String,
      patientPhone: r['patient_phone'] as String?,
      startsAt: DateTime.parse(r['starts_at'] as String).toUtc(),
      endsAt: DateTime.parse(r['ends_at'] as String).toUtc(),
      status: r['status'] as String,
      isWalkIn: r['is_walk_in'] as bool? ?? false,
      queueNo: (r['queue_no'] as num?)?.toInt(),
      cancelReason: r['cancel_reason'] as String?,
    );
  }

  /// Dari `time_off_conflicts` (tanpa dokter dan nomor antrean).
  factory ClinicAppointment.fromConflict(Map<String, dynamic> r, {required String doctorId}) => ClinicAppointment(
    id: r['id'] as String,
    doctorId: doctorId,
    patientName: r['patient_name'] as String,
    patientPhone: r['patient_phone'] as String?,
    startsAt: DateTime.parse(r['starts_at'] as String).toUtc(),
    endsAt: DateTime.parse(r['starts_at'] as String).toUtc(),
    status: r['status'] as String,
  );

  ClinicAppointment copyWith({String? status, String? cancelReason, int? queueNo}) => ClinicAppointment(
    id: id,
    doctorId: doctorId,
    doctorName: doctorName,
    patientName: patientName,
    patientPhone: patientPhone,
    startsAt: startsAt,
    endsAt: endsAt,
    status: status ?? this.status,
    isWalkIn: isWalkIn,
    queueNo: queueNo ?? this.queueNo,
    cancelReason: cancelReason ?? this.cancelReason,
  );

  /// Pasien sudah hadir atau sudah diperiksa: bisa ditagih.
  bool get billable => status == 'checked_in' || status == 'in_progress' || status == 'completed';

  bool get cancellable => status == 'confirmed' || status == 'checked_in';
}

class TimeOffEntry {
  final String id;
  final String doctorId;
  final String doctorName;
  final DateTime from; // tanggal murni
  final DateTime to;
  final String? note;
  const TimeOffEntry({
    required this.id,
    required this.doctorId,
    this.doctorName = 'Dokter',
    required this.from,
    required this.to,
    this.note,
  });
}

class ServiceItem {
  final String id;
  final String name;
  final int price;
  final bool active;
  const ServiceItem({required this.id, required this.name, required this.price, this.active = true});

  factory ServiceItem.fromRow(Map<String, dynamic> r) => ServiceItem(
    id: r['id'] as String,
    name: r['name'] as String,
    price: (r['price'] as num).toInt(),
    active: r['active'] as bool? ?? true,
  );
}
