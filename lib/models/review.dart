import '../core/wib.dart';
import 'appointment.dart';

/// Ulasan yang terbaca publik. Nama sudah disamarkan server ("S*** A***"); tanpa id pengulas maupun janji.
class Review {
  final String id;
  final int rating;
  final String? body;
  final String reviewerName;
  final String? reply;
  final DateTime postedOn;
  const Review({required this.id, required this.rating, this.body, required this.reviewerName, this.reply, required this.postedOn});

  factory Review.fromRow(Map<String, dynamic> r) => Review(
    id: r['id'] as String,
    rating: (r['rating'] as num).toInt(),
    body: r['body'] as String?,
    reviewerName: r['reviewer_name'] as String,
    reply: r['reply'] as String?,
    postedOn: parseIsoDate(r['posted_on'] as String?) ?? DateTime.utc(1970),
  );
}

/// Ulasan milik saya (dari `my_reviews`): termasuk id janji agar layar kunjungan tahu sudah diulas.
class MyReview {
  final String id;
  final String appointmentId;
  final int rating;
  final String? body;
  final String? reply;
  final bool hidden;
  const MyReview({required this.id, required this.appointmentId, required this.rating, this.body, this.reply, this.hidden = false});

  factory MyReview.fromRow(Map<String, dynamic> r) => MyReview(
    id: r['id'] as String,
    appointmentId: r['appointment_id'] as String,
    rating: (r['rating'] as num).toInt(),
    body: r['body'] as String?,
    reply: r['reply'] as String?,
    hidden: r['hidden'] as bool? ?? false,
  );
}

/// Batas panjang isi ulasan, balasan, dan alasan laporan (sama dengan database).
const reviewMaxLength = 1000;
const reportMinLength = 5;
const reportMaxLength = 500;

/// Jendela menulis ulasan: kunjungan `completed`, sampai hari ke-30 WIB sesudah selesai (hari ke-31 tutup).
bool reviewWindowOpen(Appointment a, DateTime now) {
  final done = a.completedAt;
  if (a.status != 'completed' || done == null) return false;
  return !wibDay(now).isAfter(wibDay(done).add(const Duration(days: 30)));
}

/// Laporan milik saya (pelapor) atau satu baris di daftar admin.
class AbuseReport {
  final String id;
  final String? clinicId;
  final String? clinicName;
  final String? reviewId;
  final int? reviewRating;
  final String? reviewBody;
  final String? reviewerName;
  final String reason;
  final String status; // open | dismissed | actioned
  final String reporterRef; // 8 karakter pertama id; tidak pernah nama atau telepon
  final DateTime createdAt;
  const AbuseReport({
    required this.id,
    this.clinicId,
    this.clinicName,
    this.reviewId,
    this.reviewRating,
    this.reviewBody,
    this.reviewerName,
    required this.reason,
    required this.status,
    required this.reporterRef,
    required this.createdAt,
  });

  bool get isOpen => status == 'open';
  bool get isReview => reviewId != null;

  factory AbuseReport.fromRow(Map<String, dynamic> r) {
    final review = r['reviews'];
    final clinic = r['clinics'];
    return AbuseReport(
      id: r['id'] as String,
      clinicId: r['clinic_id'] as String?,
      clinicName: clinic is Map ? clinic['name'] as String? : null,
      reviewId: r['review_id'] as String?,
      reviewRating: review is Map ? (review['rating'] as num?)?.toInt() : null,
      reviewBody: review is Map ? review['body'] as String? : null,
      reviewerName: review is Map ? review['reviewer_name'] as String? : null,
      reason: r['reason'] as String,
      status: r['status'] as String,
      reporterRef: (r['reporter_ref'] as String?) ?? '',
      createdAt: DateTime.parse(r['created_at'] as String).toUtc(),
    );
  }
}

/// Satu pemberitahuan di kotak masuk (dibuat server; isi tidak pernah memuat data kesehatan).
class AppNotification {
  final String id;
  final String title;
  final String body;
  final String? appointmentId;
  final DateTime? readAt;
  final DateTime createdAt;
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    this.appointmentId,
    this.readAt,
    required this.createdAt,
  });

  bool get isRead => readAt != null;

  factory AppNotification.fromRow(Map<String, dynamic> r) => AppNotification(
    id: r['id'] as String,
    title: r['title'] as String,
    body: r['body'] as String,
    appointmentId: r['appointment_id'] as String?,
    readAt: r['read_at'] == null ? null : DateTime.parse(r['read_at'] as String).toUtc(),
    createdAt: DateTime.parse(r['created_at'] as String).toUtc(),
  );
}
