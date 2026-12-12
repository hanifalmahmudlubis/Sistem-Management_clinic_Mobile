import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/errors.dart';
import '../core/wib.dart';
import '../models/appointment.dart';
import '../models/clinic.dart' show TimeRange;
import '../models/clinic_ops.dart' show TimeOffEntry;
import '../models/doctor_work.dart';
import '../models/partner.dart';
import '../models/record.dart';

/// Ruang kerja dokter. Membungkus call_next, skip_patient, submit_record, add_addendum dan membaca data
/// yang diizinkan RLS. Isi rekam medis, keluhan, dan profil kesehatan tidak pernah disimpan ke perangkat.
abstract class DoctorRepository {
  Future<DoctorProfile> me();

  /// Pasien dokter ini hari ini (tanggal WIB). Kosong bila dokter atau kliniknya tidak aktif.
  Future<DoctorQueue> todayQueue(DateTime now);

  /// Memanggil pasien berikutnya; id janji, atau null bila tidak ada yang menunggu.
  Future<String?> callNext();
  Future<void> skip(String appointmentId);

  /// Data pasien. Saat jendela tertutup, keluhan dan profil kesehatan tidak diminta sama sekali.
  Future<PatientView> patient(String appointmentId, DateTime now);

  Future<String> submitRecord(String appointmentId, RecordDraft draft);

  /// Rekam medis yang saya tulis (selalu terbaca, juga bila dokter dinonaktifkan). [day] = tanggal murni WIB.
  Future<List<MedicalRecord>> myRecords({String query = '', DateTime? day});
  Future<MedicalRecord> record(String id);
  Future<void> addAddendum(String recordId, String body);

  Future<DoctorSchedule> schedule(String doctorId, DateTime today);
}

const _queueColumns = 'id, patient_name, starts_at, status, queue_no, queue_pos, is_walk_in, completed_at';
const _recordColumns =
    'id, appointment_id, patient_name, doctor_name, clinic_name, subjective, objective, assessment, plan, prescriptions, '
    'patient_note, created_at';

/// Awal hari WIB (instan UTC) dari tanggal murni.
DateTime wibDayStart(DateTime day) => DateTime.utc(day.year, day.month, day.day).subtract(const Duration(hours: 7));

/// Teks pencarian aman untuk pola ILIKE: `%`, `_`, dan `\` dibaca apa adanya.
String likePattern(String q) => '%${q.trim().replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';

class SupabaseDoctorRepository implements DoctorRepository {
  SupabaseDoctorRepository(this._client);
  final SupabaseClient _client;

  @override
  Future<DoctorProfile> me() async {
    // Dokter hanya membaca satu baris doctor_licenses (miliknya); dari situ id dokter diketahui.
    final lic = await _client.from('doctor_licenses').select('doctor_id').limit(1).maybeSingle();
    if (lic == null) {
      throw const AppException('not_found', 'Akun ini belum terhubung ke data dokter.');
    }
    final id = lic['doctor_id'] as String;
    final row = await _client.from('doctors').select('id, clinic_id, name, status').eq('id', id).maybeSingle();
    if (row == null) {
      throw const AppException('not_found', 'Akun ini belum terhubung ke data dokter.');
    }
    final clinic = await _client
        .from('clinics')
        .select('id, status')
        .eq('id', row['clinic_id'] as String)
        .maybeSingle();
    return DoctorProfile(
      id: id,
      name: row['name'] as String,
      status: parseDoctorStatus(row['status']),
      clinicApproved: clinic != null && clinic['status'] == 'approved',
    );
  }

  @override
  Future<DoctorQueue> todayQueue(DateTime now) async {
    final start = wibDayStart(wibDay(now));
    final rows = await _client
        .from('appointments')
        .select(_queueColumns)
        .gte('starts_at', start.toIso8601String())
        .lt('starts_at', start.add(const Duration(days: 1)).toIso8601String())
        .inFilter('status', ['confirmed', 'checked_in', 'in_progress', 'completed'])
        .order('starts_at')
        .limit(300);
    return DoctorQueue([for (final r in rows) QueueEntry.fromRow(r)]);
  }

  @override
  Future<String?> callNext() async => await _client.rpc('call_next') as String?;

  @override
  Future<void> skip(String appointmentId) => _client.rpc('skip_patient', params: {'p_id': appointmentId});

  @override
  Future<PatientView> patient(String appointmentId, DateTime now) async {
    final row = await _client
        .from('appointments')
        .select('$_queueColumns, patient_id')
        .eq('id', appointmentId)
        .maybeSingle();
    if (row == null) {
      throw const AppException('not_found', 'Data tidak ditemukan.');
    }
    final entry = QueueEntry.fromRow(row);
    if (!patientWindowOpen(entry.status, entry.completedAt, now)) {
      return PatientView(appointment: entry, windowOpen: false);
    }
    final note = await _client
        .from('appointment_notes')
        .select('complaint')
        .eq('appointment_id', appointmentId)
        .maybeSingle();
    final pid = row['patient_id'] as String?;
    final hp = pid == null
        ? null
        : await _client
              .from('health_profiles')
              .select('birth_date, gender, allergies')
              .eq('user_id', pid)
              .maybeSingle();
    return PatientView(
      appointment: entry,
      windowOpen: true,
      complaint: note?['complaint'] as String?,
      health: hp == null ? null : HealthProfile.fromRow(hp),
    );
  }

  @override
  Future<String> submitRecord(String appointmentId, RecordDraft draft) async =>
      await _client.rpc('submit_record', params: {'p_appointment': appointmentId, 'p': draft.toPayload()}) as String;

  @override
  Future<List<MedicalRecord>> myRecords({String query = '', DateTime? day}) async {
    var q = _client.from('medical_records').select(_recordColumns);
    if (query.trim().isNotEmpty) {
      q = q.ilike('patient_name', likePattern(query));
    }
    if (day != null) {
      final start = wibDayStart(day);
      q = q
          .gte('created_at', start.toIso8601String())
          .lt('created_at', start.add(const Duration(days: 1)).toIso8601String());
    }
    final rows = await q.order('created_at', ascending: false).limit(100);
    return [for (final r in rows) MedicalRecord.fromRow(r)];
  }

  @override
  Future<MedicalRecord> record(String id) async {
    final row = await _client.from('medical_records').select(_recordColumns).eq('id', id).maybeSingle();
    if (row == null) {
      throw const AppException('not_found', 'Rekam medis tidak ditemukan.');
    }
    final add = await _client.from('record_addenda').select('body, created_at').eq('record_id', id).order('created_at');
    return MedicalRecord.fromRow(row, [
      for (final a in add)
        Addendum(body: a['body'] as String, createdAt: DateTime.parse(a['created_at'] as String).toUtc()),
    ]);
  }

  @override
  Future<void> addAddendum(String recordId, String body) =>
      _client.rpc('add_addendum', params: {'p_record': recordId, 'p_body': body});

  @override
  Future<DoctorSchedule> schedule(String doctorId, DateTime today) async {
    final rows = await _client
        .from('doctor_sessions')
        .select('weekday, start_time, end_time')
        .eq('doctor_id', doctorId)
        .order('weekday')
        .order('start_time');
    final sessions = <int, List<TimeRange>>{};
    for (final r in rows) {
      sessions
          .putIfAbsent((r['weekday'] as num).toInt(), () => [])
          .add(TimeRange(_hhmm(r['start_time']), _hhmm(r['end_time'])));
    }
    final off = await _client
        .from('doctor_time_off')
        .select('id, doctor_id, from_date, to_date, note')
        .eq('doctor_id', doctorId)
        .gte('to_date', isoDate(today))
        .order('from_date');
    return DoctorSchedule(
      sessions: sessions,
      timeOff: [
        for (final r in off)
          TimeOffEntry(
            id: r['id'] as String,
            doctorId: r['doctor_id'] as String,
            from: parseIsoDate(r['from_date'] as String)!,
            to: parseIsoDate(r['to_date'] as String)!,
            note: r['note'] as String?,
          ),
      ],
    );
  }
}

String _hhmm(Object? v) {
  final s = '$v';
  return s.length >= 5 ? s.substring(0, 5) : s;
}
