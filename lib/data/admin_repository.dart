import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/errors.dart';
import '../models/admin.dart';
import '../models/partner.dart';
import '../models/review.dart';

/// Panel admin. Membungkus fungsi database decide_clinic, decide_clinic_change, decide_doctor, suspend_clinic,
/// reactivate_clinic, add_admin_note, ditambah bacaan lewat RLS admin. Tidak pernah membaca `profiles`
/// pemohon dan tidak pernah memakai `select *`; kontak pemohon berasal dari `clinic_licenses`.
abstract class AdminRepository {
  Future<AdminOverview> overview();

  /// Klinik diajukan, usulan perubahan, dan dokter yang menunggu.
  Future<AdminQueue> pending();

  /// Semua klinik yang sudah diajukan (bukan draf), opsional disaring status.
  Future<List<ClinicSummary>> clinics({ClinicStatus? status});

  Future<ClinicFile> clinicFile(String id);
  Future<DoctorFile> doctorFile(String id);

  Future<void> decideClinic(String id, ClinicDecision decision, {String? reason, ClinicChecks? checks});
  Future<void> decideChange(String changeId, {required bool approve, String? reason});
  Future<void> decideDoctor(String id, {required bool approve, String? reason});
  Future<void> suspend(String clinicId, String reason);
  Future<void> reactivate(String clinicId, String reason);

  /// [target]: clinic | doctor | clinic_change | user.
  Future<void> addNote(String target, String targetId, String note);

  /// Laporan terbuka (terlama dulu). Pelapor hanya terlihat sebagai id pendek.
  Future<List<AbuseReport>> openReports();

  /// [action]: dismiss | hide_review | suspend_clinic. Alasan wajib (minimal 5 karakter) kecuali dismiss.
  Future<void> resolveReport(String id, String action, {String? note});

  /// Satu halaman log ([auditPageSize] baris, terbaru dulu). Kurang dari satu halaman = sudah habis.
  Future<List<AuditEntry>> auditLog({int offset = 0});
}

const _summaryColumns = 'id, name, district, status, license_expires_on';

const _doctorColumns =
    'id, name, specialty_id, fee, slot_minutes, bio, status, status_reason, specialties(name), '
    'doctor_licenses(email, sip, sip_expires_on)';

const _clinicFileColumns =
    'id, name, kind, address, district, lat, lng, phone, description, opening_hours, status, status_reason, '
    'license_expires_on, '
    'clinic_licenses(license_no, nib, pj_name, pj_sip, pj_sip_expires_on, contact_name, contact_phone, declared_at), '
    'clinic_changes(id, payload, status, reason, created_at), '
    'clinic_checks(phone_source, checked_at), '
    'doctors($_doctorColumns)';

class SupabaseAdminRepository implements AdminRepository {
  SupabaseAdminRepository(this._client);
  final SupabaseClient _client;

  Future<int> _count(String table, {String? status}) {
    final q = _client.from(table).count();
    return status == null ? q : q.eq('status', status);
  }

  @override
  Future<AdminOverview> overview() async {
    final r = await Future.wait([
      _count('clinics', status: 'submitted'),
      _count('clinic_changes', status: 'pending'),
      _count('doctors', status: 'pending'),
      _count('clinics', status: 'approved'),
      _count('clinics', status: 'suspended'),
      _count('abuse_reports', status: 'open'),
    ]);
    return AdminOverview(waiting: r[0] + r[1] + r[2], approved: r[3], suspended: r[4], openReports: r[5]);
  }

  @override
  Future<AdminQueue> pending() async {
    final r = await Future.wait([
      _client.from('clinics').select(_summaryColumns).eq('status', 'submitted').order('name'),
      _client
          .from('clinic_changes')
          .select('id, clinic_id, created_at, clinics(name)')
          .eq('status', 'pending')
          .order('created_at'),
      _client.from('doctors').select('id, name, clinics(name)').eq('status', 'pending').order('name'),
    ]);
    return AdminQueue(
      clinics: [for (final x in r[0]) ClinicSummary.fromRow(x)],
      changes: [for (final x in r[1]) QueueChange.fromRow(x)],
      doctors: [for (final x in r[2]) QueueDoctor.fromRow(x)],
    );
  }

  @override
  Future<List<ClinicSummary>> clinics({ClinicStatus? status}) async {
    final base = _client.from('clinics').select(_summaryColumns);
    final rows = await (status == null ? base.neq('status', 'draft') : base.eq('status', _statusDb(status))).order('name');
    return [for (final x in rows) ClinicSummary.fromRow(x)];
  }

  @override
  Future<ClinicFile> clinicFile(String id) async {
    final row = await _client
        .from('clinics')
        .select(_clinicFileColumns)
        .eq('id', id)
        .eq('clinic_changes.status', 'pending')
        .maybeSingle();
    if (row == null) throw businessError('not_found');
    return ClinicFile.fromRow(row);
  }

  @override
  Future<DoctorFile> doctorFile(String id) async {
    final row = await _client
        .from('doctors')
        .select('clinic_id, clinics(name), $_doctorColumns')
        .eq('id', id)
        .maybeSingle();
    if (row == null) throw businessError('not_found');
    return DoctorFile.fromRow(row);
  }

  @override
  Future<void> decideClinic(String id, ClinicDecision decision, {String? reason, ClinicChecks? checks}) =>
      _client.rpc(
        'decide_clinic',
        params: {'p_clinic': id, 'p_decision': decision.db, 'p_reason': reason, 'p_checks': checks?.toJson()},
      );

  @override
  Future<void> decideChange(String changeId, {required bool approve, String? reason}) =>
      _client.rpc('decide_clinic_change', params: {'p_change': changeId, 'p_approve': approve, 'p_reason': reason});

  @override
  Future<void> decideDoctor(String id, {required bool approve, String? reason}) =>
      _client.rpc('decide_doctor', params: {'p_doctor': id, 'p_approve': approve, 'p_reason': reason});

  @override
  Future<void> suspend(String clinicId, String reason) =>
      _client.rpc('suspend_clinic', params: {'p_clinic': clinicId, 'p_reason': reason});

  @override
  Future<void> reactivate(String clinicId, String reason) =>
      _client.rpc('reactivate_clinic', params: {'p_clinic': clinicId, 'p_reason': reason});

  @override
  Future<void> addNote(String target, String targetId, String note) =>
      _client.rpc('add_admin_note', params: {'p_target': target, 'p_target_id': targetId, 'p_note': note});

  @override
  Future<List<AbuseReport>> openReports() async {
    final rows = await _client
        .from('abuse_reports')
        .select('id, clinic_id, review_id, reason, status, reporter_ref, created_at, clinics(name), reviews(rating, body, reviewer_name)')
        .eq('status', 'open')
        .order('created_at')
        .limit(100);
    return [for (final r in rows) AbuseReport.fromRow(r)];
  }

  @override
  Future<void> resolveReport(String id, String action, {String? note}) =>
      _client.rpc('resolve_report', params: {'p_id': id, 'p_action': action, 'p_note': note});

  @override
  Future<List<AuditEntry>> auditLog({int offset = 0}) async {
    final rows = await _client
        .from('audit_logs')
        .select('id, actor_id, action, target, target_id, reason, created_at')
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .range(offset, offset + auditPageSize - 1);
    // Nama klinik untuk baris dengan target clinic (satu permintaan per halaman).
    final ids = {
      for (final r in rows)
        if (r['target'] == 'clinic' && r['target_id'] != null) r['target_id'] as String,
    };
    final names = <String, String>{};
    if (ids.isNotEmpty) {
      final clinics = await _client.from('clinics').select('id, name').inFilter('id', ids.toList());
      for (final c in clinics) {
        if (c['name'] != null) names[c['id'] as String] = c['name'] as String;
      }
    }
    return [for (final r in rows) AuditEntry.fromRow(r, clinicNames: names)];
  }
}

String _statusDb(ClinicStatus s) => switch (s) {
  ClinicStatus.draft => 'draft',
  ClinicStatus.submitted => 'submitted',
  ClinicStatus.needsRevision => 'needs_revision',
  ClinicStatus.approved => 'approved',
  ClinicStatus.rejected => 'rejected',
  ClinicStatus.suspended => 'suspended',
};
