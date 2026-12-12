import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/errors.dart';
import '../core/wib.dart';
import '../models/appointment.dart';
import '../models/clinic.dart' show ClinicSummary, OpeningHours;
import '../models/invoice.dart';
import '../models/record.dart';
import '../models/review.dart';

/// Janji, antrean, riwayat, dan data kesehatan milik pasien yang sedang masuk.
/// Semua bacaan dibatasi RLS ke baris milik sendiri; perubahan janji lewat fungsi database.
abstract class PatientRepository {
  Future<BookingTarget> bookingTarget(String doctorId);
  Future<List<Slot>> availableSlots(String doctorId, DateTime day);
  Future<String> book({required String doctorId, required DateTime startsAt, String? complaint});

  /// Janji aktif milik saya pada dokter dan jam itu (untuk memastikan `book` yang terputus sudah tersimpan).
  Future<Appointment?> findMyAppointmentAt(String doctorId, DateTime startsAt);
  Future<List<Appointment>> myAppointments();
  Future<Appointment> appointment(String id);
  Future<void> cancel(String id);
  Future<void> reschedule(String id, DateTime startsAt);

  /// Antrean langsung. Data awal dikirim segera; perubahan menyusul lewat realtime. Saat sambungan putus,
  /// nilai terakhir dikirim ulang dengan `reconnecting: true`, dan dimuat ulang saat tersambung kembali.
  Stream<QueueView> watchQueue(Appointment a);

  Future<List<MedicalRecord>> myRecords();
  Future<MedicalRecord> record(String id);
  Future<Invoice?> invoiceFor(String appointmentId);

  Future<HealthProfile> healthProfile();
  Future<void> saveHealthProfile(HealthProfile p);
  Future<String> createPatientCode();

  // --- Favorit, ulasan, laporan, dan pemberitahuan ---
  Future<bool> isFavorite(String clinicId);
  Future<void> setFavorite(String clinicId, bool on);

  /// Klinik favorit yang masih tampil di katalog (yang dibekukan atau kedaluwarsa tidak ikut), terbaru dulu.
  Future<List<ClinicSummary>> favorites();

  Future<List<MyReview>> myReviews();
  Future<void> addReview(String appointmentId, int rating, String? body);

  /// Tepat satu dari [clinicId] dan [reviewId].
  Future<void> report({String? clinicId, String? reviewId, required String reason});

  Future<List<AppNotification>> notifications();
  Future<int> unreadNotificationCount();

  /// Menandai terbaca: satu pemberitahuan ([id]) atau semua yang belum terbaca.
  Future<void> markNotificationsRead({String? id});

  /// Berdetak setiap kali janji saya berubah di server (status, jam). Dipakai untuk menyelaraskan pengingat.
  Stream<void> watchMyAppointments();

  /// Menghapus akun pasien ini (hanya peran `user`): janji mendatang dibatalkan, ulasan dihapus, nama pada janji dan
  /// tagihan dianonimkan, rekam medis tetap pada dokter penulis. Sesudah berhasil, pemanggil keluar dan membersihkan
  /// data lokal.
  Future<void> deleteMyAccount();
}

const notificationPageSize = 50;

/// `open_today` hanya ada pada `search_clinics`; untuk favorit dihitung dari jam buka dan hari ini (WIB).
ClinicSummary _favoriteSummary(Map<String, dynamic> row, int isoWeekday) {
  final hours = OpeningHours.fromJson(row['opening_hours']);
  return ClinicSummary.fromRow({...row, 'open_today': hours.forDay(isoWeekday).isNotEmpty});
}
const _clinicSummaryColumns = 'id, name, kind, address, district, lat, lng, phone, opening_hours, rating_avg, rating_count';

const _apptColumns =
    'id, clinic_id, doctor_id, starts_at, ends_at, status, is_walk_in, booking_code, cancel_reason, queue_no, reschedule_count, completed_at, '
    'clinics(name), doctors(name)';
const _recordColumns =
    'id, appointment_id, patient_name, doctor_name, clinic_name, subjective, objective, assessment, plan, prescriptions, '
    'patient_note, created_at';

class SupabasePatientRepository implements PatientRepository {
  SupabasePatientRepository(this._client);
  final SupabaseClient _client;

  String get _uid {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw const AppException('forbidden', 'Anda tidak punya akses untuk tindakan ini.');
    return id;
  }

  @override
  Future<BookingTarget> bookingTarget(String doctorId) async {
    final row = await _client
        .from('doctors')
        .select('id, name, fee, clinic_id, specialties(name), clinics(name)')
        .eq('id', doctorId)
        .eq('status', 'approved')
        .maybeSingle();
    if (row == null) throw const AppException('not_found', 'Dokter tidak ditemukan atau sedang tidak menerima janji.');
    return BookingTarget.fromRow(row);
  }

  @override
  Future<List<Slot>> availableSlots(String doctorId, DateTime day) async {
    final rows = await _client.rpc('available_slots', params: {'p_doctor': doctorId, 'p_date': isoDate(day)});
    return [for (final r in rows as List) Slot.fromRow(r as Map<String, dynamic>)];
  }

  @override
  Future<String> book({required String doctorId, required DateTime startsAt, String? complaint}) async {
    final id = await _client.rpc(
      'book',
      params: {'p_doctor': doctorId, 'p_starts_at': startsAt.toUtc().toIso8601String(), 'p_complaint': complaint},
    );
    return id as String;
  }

  @override
  Future<Appointment?> findMyAppointmentAt(String doctorId, DateTime startsAt) async {
    final row = await _client
        .from('appointments')
        .select(_apptColumns)
        .eq('patient_id', _uid)
        .eq('doctor_id', doctorId)
        .eq('starts_at', startsAt.toUtc().toIso8601String())
        .not('status', 'in', '(cancelled,no_show)')
        .limit(1);
    return row.isEmpty ? null : Appointment.fromRow(row.first);
  }

  @override
  Future<List<Appointment>> myAppointments() async {
    final rows = await _client
        .from('appointments')
        .select(_apptColumns)
        .eq('patient_id', _uid)
        .order('starts_at', ascending: false)
        .limit(100);
    return [for (final r in rows) Appointment.fromRow(r)];
  }

  @override
  Future<Appointment> appointment(String id) async {
    final row = await _client.from('appointments').select(_apptColumns).eq('id', id).eq('patient_id', _uid).maybeSingle();
    if (row == null) throw const AppException('not_found', 'Janji tidak ditemukan.');
    return Appointment.fromRow(row);
  }

  @override
  Future<void> cancel(String id) async {
    await _client.rpc('cancel_my_appointment', params: {'p_id': id});
  }

  @override
  Future<void> reschedule(String id, DateTime startsAt) async {
    await _client.rpc('reschedule', params: {'p_id': id, 'p_starts_at': startsAt.toUtc().toIso8601String()});
  }

  @override
  Stream<QueueView> watchQueue(Appointment a) {
    late StreamController<QueueView> controller;
    RealtimeChannel? channel;
    QueueView last = const QueueView.unloaded();
    var closed = false;
    var seq = 0;

    Future<void> reload() async {
      final mine0 = ++seq; // hanya jawaban terbaru yang dipakai (balasan lama tidak menimpa yang baru)
      try {
        final mine = await _client.from('appointments').select('queue_no, queue_date, status').eq('id', a.id).maybeSingle();
        final myNo = (mine?['queue_no'] as num?)?.toInt();
        final day = (mine?['queue_date'] as String?) ?? isoDate(wibDay(a.startsAt));
        final q = await _client
            .from('queue_states')
            .select('current_no, waiting_nos')
            .eq('doctor_id', a.doctorId)
            .eq('queue_date', day)
            .maybeSingle();
        if (closed || mine0 != seq) return;
        last = QueueView.compute(
          status: (mine?['status'] as String?) ?? a.status,
          myNo: myNo,
          currentNo: (q?['current_no'] as num?)?.toInt(),
          waitingNos: [for (final n in (q?['waiting_nos'] as List? ?? const [])) (n as num).toInt()],
        );
        controller.add(last);
      } catch (e) {
        // Gagal memuat: pertahankan tampilan terakhir (atau hanya tanda menyambung), jangan timpa dengan galat.
        if (!closed && mine0 == seq) controller.add(last.withReconnecting(true));
      }
    }

    controller = StreamController<QueueView>(
      onListen: () {
        channel = _client.channel('queue:${a.id}')
          ..onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'queue_states',
            filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'doctor_id', value: a.doctorId),
            callback: (_) => reload(),
          )
          ..onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'appointments',
            filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'id', value: a.id),
            callback: (_) => reload(),
          )
          ..subscribe((status, error) {
            if (closed) return;
            if (status == RealtimeSubscribeStatus.subscribed) {
              reload(); // pertama kali dan setiap tersambung kembali: muat ulang agar tidak basi
            } else {
              controller.add(last.withReconnecting(true));
            }
          });
      },
      onCancel: () async {
        closed = true;
        final c = channel;
        if (c != null) await _client.removeChannel(c);
      },
    );
    return controller.stream;
  }

  @override
  Future<List<MedicalRecord>> myRecords() async {
    final rows = await _client
        .from('medical_records')
        .select(_recordColumns)
        .eq('patient_id', _uid)
        .order('created_at', ascending: false)
        .limit(100);
    return [for (final r in rows) MedicalRecord.fromRow(r)];
  }

  @override
  Future<MedicalRecord> record(String id) async {
    final row = await _client.from('medical_records').select(_recordColumns).eq('id', id).eq('patient_id', _uid).maybeSingle();
    if (row == null) throw const AppException('not_found', 'Rekam medis tidak ditemukan.');
    final add = await _client.from('record_addenda').select('body, created_at').eq('record_id', id).order('created_at');
    return MedicalRecord.fromRow(row, [
      for (final a in add) Addendum(body: a['body'] as String, createdAt: DateTime.parse(a['created_at'] as String).toUtc()),
    ]);
  }

  @override
  Future<Invoice?> invoiceFor(String appointmentId) async {
    final row = await _client
        .from('invoices')
        .select('id, number, status, method, total, void_reason, paid_at, created_at')
        .eq('appointment_id', appointmentId)
        .eq('patient_id', _uid)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    if (row == null) return null;
    final items = await _client.from('invoice_items').select('name, price, qty').eq('invoice_id', row['id'] as String).order('id');
    return Invoice.fromRow(row, [
      for (final i in items)
        InvoiceItem(name: i['name'] as String, price: (i['price'] as num).toInt(), qty: (i['qty'] as num).toInt()),
    ]);
  }

  @override
  Future<HealthProfile> healthProfile() async {
    final row = await _client.from('health_profiles').select('birth_date, gender, allergies').eq('user_id', _uid).maybeSingle();
    return row == null ? const HealthProfile() : HealthProfile.fromRow(row);
  }

  @override
  Future<void> saveHealthProfile(HealthProfile p) async {
    final allergies = p.allergies?.trim();
    final values = {
      'birth_date': p.birthDate == null ? null : isoDate(p.birthDate!),
      'gender': p.gender,
      'allergies': allergies == null || allergies.isEmpty ? null : allergies,
    };
    // Bukan upsert: ON CONFLICT DO UPDATE menyentuh user_id, sedangkan hak update hanya tiga kolom isian.
    final uid = _uid;
    final existing = await _client.from('health_profiles').select('user_id').eq('user_id', uid).limit(1);
    if (existing.isEmpty) {
      await _client.from('health_profiles').insert({'user_id': uid, ...values});
    } else {
      await _client.from('health_profiles').update(values).eq('user_id', uid);
    }
  }

  @override
  Future<String> createPatientCode() async => (await _client.rpc('create_patient_code')) as String;

  @override
  Future<bool> isFavorite(String clinicId) async {
    final rows = await _client.from('favorites').select('clinic_id').eq('user_id', _uid).eq('clinic_id', clinicId).limit(1);
    return rows.isNotEmpty;
  }

  @override
  Future<void> setFavorite(String clinicId, bool on) async {
    final uid = _uid;
    if (on) {
      try {
        await _client.from('favorites').insert({'user_id': uid, 'clinic_id': clinicId});
      } on PostgrestException catch (e) {
        if (e.code != '23505') rethrow; // sudah ada: hasil yang diminta tercapai
      }
    } else {
      await _client.from('favorites').delete().eq('user_id', uid).eq('clinic_id', clinicId);
    }
  }

  @override
  Future<List<ClinicSummary>> favorites() async {
    final rows = await _client
        .from('favorites')
        .select('created_at, clinics($_clinicSummaryColumns)')
        .eq('user_id', _uid)
        .order('created_at', ascending: false)
        .limit(100);
    final today = wibIsoWeekday(DateTime.now().toUtc());
    return [
      for (final r in rows)
        if (r['clinics'] is Map) _favoriteSummary(Map<String, dynamic>.from(r['clinics'] as Map), today),
    ];
  }

  @override
  Future<List<MyReview>> myReviews() async {
    final rows = await _client.rpc('my_reviews');
    return [for (final r in rows as List) MyReview.fromRow(r as Map<String, dynamic>)];
  }

  @override
  Future<void> addReview(String appointmentId, int rating, String? body) async {
    final text = body?.trim();
    await _client.rpc('add_review', params: {
      'p_appointment': appointmentId,
      'p_rating': rating,
      'p_body': text == null || text.isEmpty ? null : text,
    });
  }

  @override
  Future<void> report({String? clinicId, String? reviewId, required String reason}) async {
    await _client.rpc('report', params: {'p_clinic': clinicId, 'p_review': reviewId, 'p_reason': reason});
  }

  @override
  Future<List<AppNotification>> notifications() async {
    final rows = await _client
        .from('notifications')
        .select('id, title, body, appointment_id, read_at, created_at')
        .eq('user_id', _uid)
        .order('created_at', ascending: false)
        .order('id')
        .limit(notificationPageSize);
    return [for (final r in rows) AppNotification.fromRow(r)];
  }

  @override
  Future<int> unreadNotificationCount() => _client.from('notifications').count().eq('user_id', _uid).isFilter('read_at', null);

  @override
  Future<void> markNotificationsRead({String? id}) async {
    var q = _client.from('notifications').update({'read_at': DateTime.now().toUtc().toIso8601String()}).eq('user_id', _uid).isFilter('read_at', null);
    if (id != null) q = q.eq('id', id);
    await q;
  }

  @override
  Future<void> deleteMyAccount() async {
    await _client.rpc('delete_my_account');
  }

  @override
  Stream<void> watchMyAppointments() {
    late StreamController<void> controller;
    RealtimeChannel? channel;
    controller = StreamController<void>(
      onListen: () {
        channel = _client.channel('my-appointments:$_uid')
          ..onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'appointments',
            filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'patient_id', value: _uid),
            callback: (_) => controller.add(null),
          )
          ..subscribe();
      },
      onCancel: () async {
        final c = channel;
        if (c != null) await _client.removeChannel(c);
      },
    );
    return controller.stream;
  }
}
