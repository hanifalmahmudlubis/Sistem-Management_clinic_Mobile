import 'dart:async';
import 'dart:io';

import 'package:klinikku/core/errors.dart';
import 'package:klinikku/data/patient_repository.dart';
import 'package:klinikku/models/appointment.dart';
import 'package:klinikku/models/invoice.dart';
import 'package:klinikku/models/clinic.dart' show ClinicSummary;
import 'package:klinikku/models/record.dart';
import 'package:klinikku/models/review.dart';

const fakeTarget = BookingTarget(
  doctorId: 'dr1',
  doctorName: 'dr. Ani Lubis',
  specialty: 'Umum',
  fee: 75000,
  clinicId: 'c1',
  clinicName: 'Klinik Sehat Medan',
);

Appointment fakeAppointment({
  String id = 'a1',
  DateTime? startsAt,
  String status = 'confirmed',
  int rescheduleCount = 0,
  int? queueNo,
  bool isWalkIn = false,
  DateTime? completedAt,
}) {
  final s = startsAt ?? DateTime.utc(2026, 12, 14, 2, 0); // 09.00 WIB
  return Appointment(
    id: id,
    clinicId: 'c1',
    clinicName: 'Klinik Sehat Medan',
    doctorId: 'dr1',
    doctorName: 'dr. Ani Lubis',
    startsAt: s,
    endsAt: s.add(const Duration(minutes: 15)),
    status: status,
    isWalkIn: isWalkIn,
    bookingCode: 'ABC234',
    queueNo: queueNo,
    rescheduleCount: rescheduleCount,
    completedAt: completedAt,
  );
}

MedicalRecord fakeRecord({String assessment = 'Faringitis akut berat', List<PrescriptionLine>? lines}) => MedicalRecord(
  id: 'r1',
  appointmentId: 'a1',
  patientName: 'Budi Santoso',
  doctorName: 'dr. Ani Lubis',
  clinicName: 'Klinik Sehat Medan',
  subjective: 'Nyeri menelan dua hari',
  objective: 'Tonsil hiperemis',
  assessment: assessment,
  plan: 'Istirahat dan banyak minum',
  prescriptions:
      lines ??
      const [
        PrescriptionLine(name: 'Parasetamol 500 mg', dose: '3 x 1', instructions: 'Sesudah makan'),
        PrescriptionLine(name: 'Amoksisilin 500 mg', dose: '3 x 1', instructions: 'Habiskan'),
      ],
  patientNote: 'Kontrol bila demam lebih dari 3 hari',
  createdAt: DateTime.utc(2026, 12, 14, 3, 0),
  addenda: [Addendum(body: 'Hasil lab normal', createdAt: DateTime.utc(2026, 12, 15, 3, 0))],
);

/// Repositori pasien palsu. Semua panggilan dicatat di [calls].
class FakePatientRepository implements PatientRepository {
  final calls = <String>[];
  BookingTarget target = fakeTarget;
  List<Slot> slots = [
    for (final h in [2, 3]) Slot(startsAt: DateTime.utc(2026, 12, 14, h), endsAt: DateTime.utc(2026, 12, 14, h, 15)),
  ];
  List<Appointment> appointments = [];
  Object? appointmentsError;
  List<MedicalRecord> records = [];
  Invoice? invoice;
  HealthProfile health = const HealthProfile();
  bool healthRowExists = false;
  final healthWrites = <String>[];
  String patientCode = 'ABCD2345';

  /// Galat berurutan untuk panggilan `book` berikutnya (null = berhasil).
  final bookFailures = <Object?>[];
  Future<void>? bookGate;
  Object? cancelError;
  Object? rescheduleError;
  Object? existingCheckError;

  /// Janji yang "sudah tersimpan" walau jawaban `book` hilang.
  Appointment? existing;
  int slotLoads = 0;
  final queue = StreamController<QueueView>.broadcast();
  int queueListens = 0;

  @override
  Future<BookingTarget> bookingTarget(String doctorId) async => target;

  @override
  Future<List<Slot>> availableSlots(String doctorId, DateTime day) async {
    slotLoads++;
    calls.add('slots:${day.toIso8601String()}');
    return slots;
  }

  @override
  Future<String> book({required String doctorId, required DateTime startsAt, String? complaint}) async {
    calls.add('book:$doctorId:${startsAt.toUtc().toIso8601String()}:${complaint ?? ''}');
    await bookGate;
    if (bookFailures.isNotEmpty) {
      final f = bookFailures.removeAt(0);
      if (f != null) throw f;
    }
    return 'a-new';
  }

  @override
  Future<Appointment?> findMyAppointmentAt(String doctorId, DateTime startsAt) async {
    calls.add('find');
    final e = existingCheckError;
    if (e != null) throw e;
    return existing;
  }

  @override
  Future<List<Appointment>> myAppointments() async {
    final e = appointmentsError;
    if (e != null) throw e;
    return appointments;
  }

  @override
  Future<Appointment> appointment(String id) async {
    final f = appointments.where((a) => a.id == id);
    if (f.isNotEmpty) return f.first;
    return fakeAppointment(id: id);
  }

  @override
  Future<void> cancel(String id) async {
    calls.add('cancel:$id');
    final e = cancelError;
    if (e != null) throw e;
  }

  @override
  Future<void> reschedule(String id, DateTime startsAt) async {
    calls.add('reschedule:$id:${startsAt.toUtc().toIso8601String()}');
    final e = rescheduleError;
    if (e != null) throw e;
  }

  @override
  Stream<QueueView> watchQueue(Appointment a) {
    queueListens++;
    return queue.stream;
  }

  @override
  Future<List<MedicalRecord>> myRecords() async => records;

  @override
  Future<MedicalRecord> record(String id) async {
    final f = records.where((r) => r.id == id);
    if (f.isEmpty) throw const AppException('not_found', 'Rekam medis tidak ditemukan.');
    return f.first;
  }

  @override
  Future<Invoice?> invoiceFor(String appointmentId) async => invoice;

  @override
  Future<HealthProfile> healthProfile() async => health;

  @override
  Future<void> saveHealthProfile(HealthProfile p) async {
    // Meniru hak tabel: INSERT (user_id, ...) sekali, sesudahnya UPDATE hanya (birth_date, gender, allergies).
    // Upsert yang menyentuh user_id pada baris yang sudah ada ditolak seperti di database.
    healthWrites.add(healthRowExists ? 'update' : 'insert');
    healthRowExists = true;
    calls.add('saveHealth:${p.birthDate?.toIso8601String()}:${p.gender}:${p.allergies}');
    health = p;
  }

  @override
  Future<String> createPatientCode() async {
    calls.add('code');
    return patientCode;
  }

  // --- Favorit, ulasan, laporan, pemberitahuan ---
  final favoriteIds = <String>{};
  List<ClinicSummary> favoriteClinics = [];
  List<MyReview> reviewsMine = [];
  Object? reviewError;
  Object? reportError;
  Future<void>? reviewGate;
  List<AppNotification> inbox = [];
  final appointmentChanges = StreamController<void>.broadcast();

  @override
  Future<bool> isFavorite(String clinicId) async => favoriteIds.contains(clinicId);

  @override
  Future<void> setFavorite(String clinicId, bool on) async {
    calls.add('favorite:$clinicId:$on');
    on ? favoriteIds.add(clinicId) : favoriteIds.remove(clinicId);
  }

  @override
  Future<List<ClinicSummary>> favorites() async => favoriteClinics;

  @override
  Future<List<MyReview>> myReviews() async => reviewsMine;

  @override
  Future<void> addReview(String appointmentId, int rating, String? body) async {
    calls.add('review:$appointmentId:$rating:${body ?? ''}');
    await reviewGate;
    final e = reviewError;
    if (e != null) throw e;
    reviewsMine = [...reviewsMine, MyReview(id: 'rv-new', appointmentId: appointmentId, rating: rating, body: body)];
  }

  @override
  Future<void> report({String? clinicId, String? reviewId, required String reason}) async {
    calls.add('report:${clinicId ?? ''}:${reviewId ?? ''}:$reason');
    final e = reportError;
    if (e != null) throw e;
  }

  @override
  Future<List<AppNotification>> notifications() async => inbox;

  @override
  Future<int> unreadNotificationCount() async => inbox.where((n) => !n.isRead).length;

  @override
  Future<void> markNotificationsRead({String? id}) async {
    calls.add('markRead:${id ?? 'all'}');
    inbox = [
      for (final n in inbox)
        if (!n.isRead && (id == null || n.id == id))
          AppNotification(id: n.id, title: n.title, body: n.body, appointmentId: n.appointmentId, readAt: DateTime.utc(2026, 12, 11, 3), createdAt: n.createdAt)
        else
          n,
    ];
  }

  @override
  Stream<void> watchMyAppointments() => appointmentChanges.stream;

  Object? deleteError;
  Future<void>? deleteGate;
  bool accountDeleted = false;

  /// Server berhasil menghapus, tetapi jawabannya hilang (galat jaringan pada panggilan itu).
  bool loseDeleteResponse = false;

  /// Seperti server: sesudah berhasil, semua data milik pasien tidak terbaca lagi (janji, rekam medis, favorit,
  /// ulasan, pemberitahuan); pemanggil kedua ditolak `forbidden` karena profil sudah tidak ada.
  @override
  Future<void> deleteMyAccount() async {
    calls.add('deleteAccount');
    await deleteGate;
    final e = deleteError;
    if (e != null) throw e;
    if (accountDeleted) throw businessError('forbidden');
    accountDeleted = true;
    appointments = [];
    records = [];
    favoriteIds.clear();
    favoriteClinics = [];
    reviewsMine = [];
    inbox = [];
    if (loseDeleteResponse) {
      loseDeleteResponse = false;
      throw const SocketException('respons hilang');
    }
  }
}
