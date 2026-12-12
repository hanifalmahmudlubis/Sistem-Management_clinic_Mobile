import '../core/wib.dart';

/// Jam janji yang masih bisa dipesan (dari `available_slots`).
class Slot {
  final DateTime startsAt;
  final DateTime endsAt;
  const Slot({required this.startsAt, required this.endsAt});

  factory Slot.fromRow(Map<String, dynamic> r) =>
      Slot(startsAt: DateTime.parse(r['starts_at'] as String).toUtc(), endsAt: DateTime.parse(r['ends_at'] as String).toUtc());
}

/// Dokter yang akan dipesan beserta kliniknya (untuk ringkasan pada layar janji).
class BookingTarget {
  final String doctorId;
  final String doctorName;
  final String specialty;
  final int fee;
  final String clinicId;
  final String clinicName;
  const BookingTarget({
    required this.doctorId,
    required this.doctorName,
    required this.specialty,
    required this.fee,
    required this.clinicId,
    required this.clinicName,
  });

  factory BookingTarget.fromRow(Map<String, dynamic> r) {
    final spec = r['specialties'];
    final clinic = r['clinics'];
    return BookingTarget(
      doctorId: r['id'] as String,
      doctorName: r['name'] as String,
      specialty: spec is Map ? '${spec['name']}' : '',
      fee: (r['fee'] as num?)?.toInt() ?? 0,
      clinicId: r['clinic_id'] as String,
      clinicName: clinic is Map ? '${clinic['name']}' : 'Klinik',
    );
  }
}

/// Batas ubah jadwal dan pembatalan oleh pasien (sama dengan aturan server).
const changeCutoff = Duration(hours: 2);
const maxReschedules = 2;

class Appointment {
  final String id;
  final String clinicId;
  final String clinicName;
  final String doctorId;
  final String doctorName;
  final DateTime startsAt;
  final DateTime endsAt;
  final String status;
  final bool isWalkIn;
  final String? bookingCode;
  final String? cancelReason;
  final int? queueNo;
  final int rescheduleCount;

  /// Saat kunjungan selesai (hanya terisi untuk status `completed`); dasar jendela ulasan 30 hari.
  final DateTime? completedAt;
  const Appointment({
    required this.id,
    required this.clinicId,
    required this.clinicName,
    required this.doctorId,
    required this.doctorName,
    required this.startsAt,
    required this.endsAt,
    required this.status,
    this.isWalkIn = false,
    this.bookingCode,
    this.cancelReason,
    this.queueNo,
    this.rescheduleCount = 0,
    this.completedAt,
  });

  factory Appointment.fromRow(Map<String, dynamic> r) {
    final clinic = r['clinics'];
    final doctor = r['doctors'];
    return Appointment(
      id: r['id'] as String,
      clinicId: r['clinic_id'] as String,
      clinicName: clinic is Map ? '${clinic['name']}' : 'Klinik',
      doctorId: r['doctor_id'] as String,
      doctorName: doctor is Map ? '${doctor['name']}' : 'Dokter',
      startsAt: DateTime.parse(r['starts_at'] as String).toUtc(),
      endsAt: DateTime.parse(r['ends_at'] as String).toUtc(),
      status: r['status'] as String,
      isWalkIn: r['is_walk_in'] as bool? ?? false,
      bookingCode: r['booking_code'] as String?,
      cancelReason: r['cancel_reason'] as String?,
      queueNo: (r['queue_no'] as num?)?.toInt(),
      rescheduleCount: (r['reschedule_count'] as num?)?.toInt() ?? 0,
      completedAt: r['completed_at'] == null ? null : DateTime.parse(r['completed_at'] as String).toUtc(),
    );
  }

  /// Janji yang masih berjalan (belum selesai, batal, atau tidak hadir).
  bool get isOpen => status == 'confirmed' || status == 'checked_in' || status == 'in_progress';

  /// Hanya janji `confirmed` hasil booking yang bisa diubah atau dibatalkan pasien.
  bool get isChangeable => status == 'confirmed' && !isWalkIn;

  /// Masih lebih dari 2 jam sebelum mulai (server tetap yang menentukan).
  bool beforeCutoff(DateTime now) => startsAt.difference(now) >= changeCutoff;

  bool get reschedulesLeft => rescheduleCount < maxReschedules;

  /// Janji hari ini menurut WIB: antrean langsung ditampilkan.
  bool isToday(DateTime now) => wibDay(startsAt) == wibDay(now);
}

/// Keadaan antrean dokter pada hari janji, dilihat dari satu pasien.
class QueueView {
  final int? myNo;
  final int? currentNo;
  final int ahead;

  /// Status janji saya saat data ini dimuat (untuk tidak menampilkan antrean pada kunjungan yang sudah berakhir).
  final String status;

  /// false = belum pernah berhasil memuat (mis. realtime tidak pernah tersambung): jangan tampilkan angka apa pun.
  final bool loaded;

  /// Realtime terputus: data terakhir tetap tampil sambil menyambung kembali.
  final bool reconnecting;
  const QueueView({
    this.myNo,
    this.currentNo,
    this.ahead = 0,
    this.status = 'confirmed',
    this.loaded = true,
    this.reconnecting = false,
  });

  /// Belum ada data sama sekali.
  const QueueView.unloaded({bool reconnecting = false}) : this(loaded: false, reconnecting: reconnecting);

  /// [waitingNos] berurutan menurut giliran (pasien yang dilewati ada di belakang, nomornya tetap).
  /// Yang di depan saya = yang menunggu sebelum nomor saya pada urutan itu; hanya berarti saat status `checked_in`.
  factory QueueView.compute({int? myNo, int? currentNo, List<int> waitingNos = const [], String status = 'checked_in'}) {
    final i = status == 'checked_in' && myNo != null ? waitingNos.indexOf(myNo) : -1;
    return QueueView(myNo: myNo, currentNo: currentNo, ahead: i < 0 ? 0 : i, status: status);
  }

  /// Janji sedang aktif dalam antrean (sudah check-in, belum selesai).
  bool get inQueue => status == 'checked_in' || status == 'in_progress';

  /// Kunjungan sudah berakhir: tidak ada antrean lagi.
  bool get ended => status == 'completed' || status == 'cancelled' || status == 'no_show';

  QueueView withReconnecting(bool v) =>
      QueueView(myNo: myNo, currentNo: currentNo, ahead: ahead, status: status, loaded: loaded, reconnecting: v);

  @override
  bool operator ==(Object other) =>
      other is QueueView &&
      other.myNo == myNo &&
      other.currentNo == currentNo &&
      other.ahead == ahead &&
      other.status == status &&
      other.loaded == loaded &&
      other.reconnecting == reconnecting;
  @override
  int get hashCode => Object.hash(myNo, currentNo, ahead, status, loaded, reconnecting);
}

class HealthProfile {
  final DateTime? birthDate; // tanggal murni
  final String? gender; // 'L' | 'P'
  final String? allergies;
  const HealthProfile({this.birthDate, this.gender, this.allergies});

  factory HealthProfile.fromRow(Map<String, dynamic> r) => HealthProfile(
    birthDate: parseIsoDate(r['birth_date'] as String?),
    gender: r['gender'] as String?,
    allergies: r['allergies'] as String?,
  );
}
