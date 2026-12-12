import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/errors.dart';
import '../core/ops_logic.dart';
import '../core/wib.dart';
import '../models/clinic.dart' show TimeRange;
import '../models/clinic_ops.dart';
import '../models/invoice.dart';
import '../models/partner.dart';
import '../models/report.dart';

/// Pendaftaran dan pengelolaan klinik serta undangan dokter. Membungkus fungsi database
/// (start_clinic, save_clinic_draft, submit_clinic, request_clinic_change, add_doctor, ...).
/// Tidak pernah memakai `select *` pada clinics/doctors/profiles.
abstract class ClinicRepository {
  /// Klinik milik akun ini (draf atau sudah berjalan), atau null bila belum ada.
  Future<OwnClinic?> myClinic();

  /// Memulai draf (atau mengembalikan klinik yang sudah ada). [directoryId] = entri direktori OSM.
  Future<String> startClinic({String? directoryId});

  /// Menyimpan sebagian isian draf (satu langkah formulir).
  Future<void> saveDraft(Map<String, Object?> fields);
  Future<void> submit();

  /// Usulan perubahan data terverifikasi (nama, alamat, izin, penanggung jawab).
  Future<void> requestChange(Map<String, Object?> fields);

  /// Kolom bebas klinik approved: deskripsi dan jam buka. Telepon kantor dan koordinat lewat [requestChange].
  Future<void> updateProfile(String clinicId, {String? description, WeeklyHours? openingHours});

  Future<List<StaffDoctor>> doctors(String clinicId);
  Future<String> addDoctor(Map<String, Object?> fields);
  Future<void> updateDoctor(String id, Map<String, Object?> fields);
  Future<void> setDoctorActive(String id, bool active);

  /// Kode undangan 8 karakter, berlaku 7 hari, sekali pakai. Hanya dikembalikan sekali.
  Future<String> createInvite(String doctorId);

  Future<WeeklyHours> doctorSessions(String doctorId);
  Future<void> saveDoctorSessions(String doctorId, WeeklyHours sessions);

  /// Dokter menghubungkan akunnya dengan kode undangan.
  Future<void> acceptInvite(String code);

  // --- Operasional harian (hanya klinik approved; server yang menjaga haknya) ---

  /// Janji klinik pada satu hari kalender WIB ([day] = tanggal murni), urut jam.
  Future<List<ClinicAppointment>> appointmentsOn(String clinicId, DateTime day);

  /// Ada janji mendatang (terkonfirmasi atau sudah check-in) pada dokter ini.
  Future<bool> hasUpcomingAppointments(String doctorId);

  /// Check-in dengan kode booking; mengembalikan id janji. Kode dirapikan ([normalizeCode]) sebelum dikirim.
  Future<String> checkIn(String code);

  /// Pasien datang langsung. Kode pasien yang salah/terpakai/kedaluwarsa menghasilkan galat `patient_code_invalid`
  /// (server mengembalikan NULL; itu tidak pernah dianggap berhasil).
  Future<String> addWalkIn({required String doctorId, required String name, required String phone, String? patientCode});

  Future<void> clinicCancel(String appointmentId, String reason);

  /// Balasan klinik atas satu ulasan (sekali; tidak bisa diubah atau dihapus).
  Future<void> replyReview(String reviewId, String reply);
  Future<void> markNoShow(String appointmentId);

  /// Janji dokter yang bentrok dengan rentang cuti ([from], [to] tanggal murni).
  Future<List<ClinicAppointment>> timeOffConflicts(String doctorId, DateTime from, DateTime to);
  Future<List<TimeOffEntry>> timeOffList(String clinicId, {required DateTime today});
  Future<String> addTimeOff({
    required String doctorId,
    required DateTime from,
    required DateTime to,
    String? note,
    required bool cancelConflicts,
  });

  Future<List<ServiceItem>> services(String clinicId);
  Future<void> saveService({
    String? id,
    required String clinicId,
    required String name,
    required int price,
    required bool active,
  });

  Future<List<Invoice>> invoices(String clinicId);
  Future<Invoice> invoice(String id);

  /// Janji yang sudah check-in/diperiksa/selesai dalam beberapa hari terakhir dan belum punya tagihan aktif.
  Future<List<ClinicAppointment>> invoiceCandidates(String clinicId, {required DateTime now});
  Future<String> createInvoice(String appointmentId, List<DraftLine> lines);
  Future<void> payInvoice(String id, String method);
  Future<void> voidInvoice(String id, String reason);

  /// Laporan klinik sendiri untuk hari WIB [from] sampai [to] (tanggal murni, kedua ujung termasuk, maksimal 366
  /// hari). Klinik yang dibekukan tetap dapat membacanya. Satu baris per dokter, termasuk yang bernilai nol.
  Future<List<ReportRow>> clinicReport(DateTime from, DateTime to);
}

const _ownClinicColumns =
    'id, name, kind, address, district, lat, lng, phone, description, opening_hours, status, status_reason, '
    'license_expires_on, '
    'clinic_licenses(license_no, nib, pj_name, pj_sip, pj_sip_expires_on, contact_name, contact_phone, declared_at), '
    'clinic_changes(id, payload, status, reason, created_at)';

const _staffDoctorColumns =
    'id, name, specialty_id, fee, slot_minutes, bio, status, status_reason, specialties(name), '
    'doctor_licenses(email, sip, sip_expires_on)';

const _appointmentColumns =
    'id, doctor_id, patient_name, patient_phone, starts_at, ends_at, status, is_walk_in, queue_no, cancel_reason, doctors(name)';

const _invoiceColumns = 'id, appointment_id, number, status, method, total, void_reason, paid_at, created_at, patient_name';

/// Janji yang masih bisa ditagih diambil dari beberapa hari terakhir saja.
const invoiceLookbackDays = 7;

Map<String, List<List<String>>> weeklyToJson(WeeklyHours h) => {
  for (final e in h.entries)
    if (e.value.isNotEmpty) '${e.key}': [for (final r in e.value) [r.start, r.end]],
};

class SupabaseClinicRepository implements ClinicRepository {
  SupabaseClinicRepository(this._client);
  final SupabaseClient _client;

  @override
  Future<OwnClinic?> myClinic() async {
    final id = await _client.rpc('my_clinic_id');
    if (id == null) return null;
    final row = await _client
        .from('clinics')
        .select(_ownClinicColumns)
        .eq('id', id as String)
        .order('created_at', referencedTable: 'clinic_changes', ascending: false)
        .limit(1, referencedTable: 'clinic_changes')
        .maybeSingle();
    return row == null ? null : OwnClinic.fromRow(row);
  }

  @override
  Future<String> startClinic({String? directoryId}) async =>
      await _client.rpc('start_clinic', params: {'p_directory_id': directoryId}) as String;

  @override
  Future<void> saveDraft(Map<String, Object?> fields) => _client.rpc('save_clinic_draft', params: {'p': fields});

  @override
  Future<void> submit() => _client.rpc('submit_clinic');

  @override
  Future<void> requestChange(Map<String, Object?> fields) =>
      _client.rpc('request_clinic_change', params: {'p': fields});

  @override
  Future<void> updateProfile(String clinicId, {String? description, WeeklyHours? openingHours}) async {
    final values = <String, Object?>{
      'description': ?description,
      if (openingHours != null) 'opening_hours': weeklyToJson(openingHours),
    };
    if (values.isEmpty) return;
    final rows = await _client.from('clinics').update(values).eq('id', clinicId).select('id');
    if (rows.isEmpty) throw businessError('forbidden');
  }

  @override
  Future<List<StaffDoctor>> doctors(String clinicId) async {
    final rows = await _client.from('doctors').select(_staffDoctorColumns).eq('clinic_id', clinicId).order('name');
    return [for (final r in rows) StaffDoctor.fromRow(r)];
  }

  @override
  Future<String> addDoctor(Map<String, Object?> fields) async =>
      await _client.rpc('add_doctor', params: {'p': fields}) as String;

  @override
  Future<void> updateDoctor(String id, Map<String, Object?> fields) =>
      _client.rpc('update_doctor', params: {'p_doctor': id, 'p': fields});

  @override
  Future<void> setDoctorActive(String id, bool active) =>
      _client.rpc('set_doctor_active', params: {'p_doctor': id, 'p_active': active});

  @override
  Future<String> createInvite(String doctorId) async =>
      await _client.rpc('create_doctor_invite', params: {'p_doctor': doctorId}) as String;

  @override
  Future<WeeklyHours> doctorSessions(String doctorId) async {
    final rows = await _client
        .from('doctor_sessions')
        .select('weekday, start_time, end_time')
        .eq('doctor_id', doctorId)
        .order('weekday')
        .order('start_time');
    final out = <int, List<TimeRange>>{};
    for (final r in rows) {
      final day = (r['weekday'] as num).toInt();
      out.putIfAbsent(day, () => []).add(TimeRange(_hhmm(r['start_time']), _hhmm(r['end_time'])));
    }
    return out;
  }

  @override
  Future<void> saveDoctorSessions(String doctorId, WeeklyHours sessions) async {
    // Satu panggilan atomik: database memeriksa format dan tumpang tindih, lalu mengganti seluruh jadwal.
    await _client.rpc('save_doctor_sessions', params: {
      'p_doctor': doctorId,
      'p_sessions': [
        for (final e in sessions.entries)
          for (final r in e.value) {'weekday': e.key, 'start': r.start, 'end': r.end},
      ],
    });
  }

  @override
  Future<void> acceptInvite(String code) async {
    final result = await _client.rpc('accept_doctor_invite', params: {'p_code': code});
    if (result != 'accepted') throw businessError('invite_invalid');
  }

  // --- Operasional harian ---

  @override
  Future<List<ClinicAppointment>> appointmentsOn(String clinicId, DateTime day) async {
    final b = wibDayBoundsUtc(day);
    final rows = await _client
        .from('appointments')
        .select(_appointmentColumns)
        .eq('clinic_id', clinicId)
        .gte('starts_at', b.start.toIso8601String())
        .lt('starts_at', b.end.toIso8601String())
        .order('starts_at');
    return [for (final r in rows) ClinicAppointment.fromRow(r)];
  }

  @override
  Future<bool> hasUpcomingAppointments(String doctorId) async {
    final rows = await _client
        .from('appointments')
        .select('id')
        .eq('doctor_id', doctorId)
        .inFilter('status', ['confirmed', 'checked_in'])
        .gte('starts_at', DateTime.now().toUtc().toIso8601String())
        .limit(1);
    return rows.isNotEmpty;
  }

  @override
  Future<String> checkIn(String code) async {
    final clean = normalizeCode(code);
    if (clean.isEmpty) throw businessError('invalid_code');
    return await _client.rpc('check_in', params: {'p_code': clean}) as String;
  }

  @override
  Future<String> addWalkIn({
    required String doctorId,
    required String name,
    required String phone,
    String? patientCode,
  }) async {
    final code = patientCode == null ? '' : normalizeCode(patientCode);
    final result = await _client.rpc('add_walk_in', params: {
      'p_doctor': doctorId,
      'p_name': name,
      'p_phone': phone,
      'p_patient_code': code.isEmpty ? null : code,
    });
    return walkInResult(result, hadPatientCode: code.isNotEmpty);
  }

  @override
  Future<void> clinicCancel(String appointmentId, String reason) =>
      _client.rpc('clinic_cancel', params: {'p_id': appointmentId, 'p_reason': reason});

  @override
  Future<void> replyReview(String reviewId, String reply) =>
      _client.rpc('reply_review', params: {'p_review': reviewId, 'p_reply': reply.trim()});

  @override
  Future<void> markNoShow(String appointmentId) => _client.rpc('mark_no_show', params: {'p_id': appointmentId});

  @override
  Future<List<ClinicAppointment>> timeOffConflicts(String doctorId, DateTime from, DateTime to) async {
    final rows = await _client.rpc('time_off_conflicts', params: {
      'p_doctor': doctorId,
      'p_from': isoDate(from),
      'p_to': isoDate(to),
    }) as List;
    return [for (final r in rows) ClinicAppointment.fromConflict(r as Map<String, dynamic>, doctorId: doctorId)];
  }

  @override
  Future<List<TimeOffEntry>> timeOffList(String clinicId, {required DateTime today}) async {
    final rows = await _client
        .from('doctor_time_off')
        .select('id, doctor_id, from_date, to_date, note, doctors!inner(name, clinic_id)')
        .eq('doctors.clinic_id', clinicId)
        .gte('to_date', isoDate(today))
        .order('from_date');
    return [
      for (final r in rows)
        TimeOffEntry(
          id: r['id'] as String,
          doctorId: r['doctor_id'] as String,
          doctorName: r['doctors'] is Map ? '${(r['doctors'] as Map)['name']}' : 'Dokter',
          from: parseIsoDate(r['from_date'] as String)!,
          to: parseIsoDate(r['to_date'] as String)!,
          note: r['note'] as String?,
        ),
    ];
  }

  @override
  Future<String> addTimeOff({
    required String doctorId,
    required DateTime from,
    required DateTime to,
    String? note,
    required bool cancelConflicts,
  }) async =>
      await _client.rpc('add_time_off', params: {
            'p_doctor': doctorId,
            'p_from': isoDate(from),
            'p_to': isoDate(to),
            'p_note': note,
            'p_cancel_conflicts': cancelConflicts,
          })
          as String;

  @override
  Future<List<ServiceItem>> services(String clinicId) async {
    final rows = await _client
        .from('services')
        .select('id, name, price, active')
        .eq('clinic_id', clinicId)
        .order('name');
    return [for (final r in rows) ServiceItem.fromRow(r)];
  }

  @override
  Future<void> saveService({
    String? id,
    required String clinicId,
    required String name,
    required int price,
    required bool active,
  }) async {
    if (id == null) {
      await _client.from('services').insert({'clinic_id': clinicId, 'name': name, 'price': price, 'active': active});
      return;
    }
    final rows = await _client
        .from('services')
        .update({'name': name, 'price': price, 'active': active})
        .eq('id', id)
        .select('id');
    if (rows.isEmpty) throw businessError('forbidden');
  }

  @override
  Future<List<Invoice>> invoices(String clinicId) async {
    final rows = await _client
        .from('invoices')
        .select(_invoiceColumns)
        .eq('clinic_id', clinicId)
        .order('created_at', ascending: false)
        .limit(100);
    return [for (final r in rows) Invoice.fromRow(r, const [])];
  }

  @override
  Future<Invoice> invoice(String id) async {
    final row = await _client.from('invoices').select(_invoiceColumns).eq('id', id).maybeSingle();
    if (row == null) throw businessError('not_found');
    final items = await _client.from('invoice_items').select('name, price, qty').eq('invoice_id', id).order('id');
    return Invoice.fromRow(row, [
      for (final i in items)
        InvoiceItem(name: i['name'] as String, price: (i['price'] as num).toInt(), qty: (i['qty'] as num).toInt()),
    ]);
  }

  @override
  Future<List<ClinicAppointment>> invoiceCandidates(String clinicId, {required DateTime now}) async {
    final since = now.toUtc().subtract(const Duration(days: invoiceLookbackDays));
    final rows = await _client
        .from('appointments')
        .select(_appointmentColumns)
        .eq('clinic_id', clinicId)
        .inFilter('status', ['checked_in', 'in_progress', 'completed'])
        .gte('starts_at', since.toIso8601String())
        .order('starts_at', ascending: false)
        .limit(50); // inFilter berikutnya memuat id-nya di URL: jaga tetap pendek
    final all = [for (final r in rows) ClinicAppointment.fromRow(r)];
    if (all.isEmpty) return all;
    final billed = await _client
        .from('invoices')
        .select('appointment_id')
        .eq('clinic_id', clinicId)
        .neq('status', 'void')
        .inFilter('appointment_id', [for (final a in all) a.id]);
    final taken = {for (final b in billed) b['appointment_id'] as String};
    return [for (final a in all) if (!taken.contains(a.id)) a];
  }

  @override
  Future<String> createInvoice(String appointmentId, List<DraftLine> lines) async {
    final problem = validateDraft(lines);
    if (problem != null) throw businessError('invalid_items');
    return await _client.rpc('create_invoice', params: {'p_appointment': appointmentId, 'p_items': draftToJson(lines)})
        as String;
  }

  @override
  Future<void> payInvoice(String id, String method) => _client.rpc('pay_invoice', params: {'p_id': id, 'p_method': method});

  @override
  Future<void> voidInvoice(String id, String reason) => _client.rpc('void_invoice', params: {'p_id': id, 'p_reason': reason});

  @override
  Future<List<ReportRow>> clinicReport(DateTime from, DateTime to) async {
    final rows = await _client.rpc('clinic_report', params: {'p_from': isoDate(from), 'p_to': isoDate(to)}) as List;
    return [for (final r in rows) ReportRow.fromJson(Map<String, dynamic>.from(r as Map))];
  }
}

String _hhmm(Object? v) {
  final s = '$v';
  return s.length >= 5 ? s.substring(0, 5) : s;
}
