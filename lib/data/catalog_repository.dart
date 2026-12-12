import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/errors.dart';
import '../models/clinic.dart';
import '../models/doctor.dart';
import '../models/review.dart';

const catalogPageSize = 20;
const directoryPageSize = 50;
const reviewPageSize = 10;

/// Bacaan katalog publik (boleh tanpa login). Tidak pernah memakai `select *` pada clinics/doctors.
abstract class CatalogRepository {
  Future<List<ClinicSummary>> search(ClinicFilter f, {int offset = 0});
  Future<ClinicDetail> clinic(String id);
  Future<List<Specialty>> specialties();
  Future<List<DirectoryClinic>> directory({String query = '', int offset = 0});
  Future<DirectoryClinic> directoryClinic(String id);

  /// Ulasan terbuka satu klinik, terbaru dulu. Nama sudah disamarkan server; tanpa id pengulas atau janji.
  Future<List<Review>> reviews(String clinicId, {int offset = 0});
}

const _clinicColumns =
    'id, name, kind, address, district, lat, lng, phone, description, opening_hours, rating_avg, rating_count';
const _doctorColumns =
    'id, name, fee, bio, specialties(name), doctor_sessions(weekday, start_time, end_time)';
const _directoryColumns = 'id, name, lat, lng, district';

String _likePattern(String q) {
  final escaped = q
      .trim()
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
  return '%$escaped%';
}

class SupabaseCatalogRepository implements CatalogRepository {
  SupabaseCatalogRepository(this._client);
  final SupabaseClient _client;

  @override
  Future<List<ClinicSummary>> search(ClinicFilter f, {int offset = 0}) async {
    final rows = await _client.rpc(
      'search_clinics',
      params: {
        'p_query': f.query.trim().isEmpty ? null : f.query.trim(),
        'p_district': f.district,
        'p_specialty': f.specialtyId,
        'p_open_today': f.openToday,
        'p_sort': f.sort,
        'p_limit': catalogPageSize,
        'p_offset': offset,
      },
    );
    return [
      for (final r in rows as List)
        ClinicSummary.fromRow(r as Map<String, dynamic>),
    ];
  }

  @override
  Future<ClinicDetail> clinic(String id) async {
    final row = await _client
        .from('clinics')
        .select(_clinicColumns)
        .eq('id', id)
        .maybeSingle();
    if (row == null) {
      throw const AppException('not_found', 'Klinik tidak ditemukan atau belum tersedia.');
    }
    final docs = await _client
        .from('doctors')
        .select(_doctorColumns)
        .eq('clinic_id', id)
        .eq('status', 'approved')
        .order('name');
    return ClinicDetail.fromRow(row, [for (final d in docs) Doctor.fromRow(d)]);
  }

  @override
  Future<List<Specialty>> specialties() async {
    final rows = await _client
        .from('specialties')
        .select('id, name')
        .order('name');
    return [for (final r in rows) Specialty.fromRow(r)];
  }

  @override
  Future<List<DirectoryClinic>> directory({
    String query = '',
    int offset = 0,
  }) async {
    var q = _client
        .from('directory_clinics')
        .select(_directoryColumns)
        .isFilter('claimed_by', null);
    if (query.trim().isNotEmpty) q = q.ilike('name', _likePattern(query));
    final rows = await q
        .order('name')
        .order('id')
        .range(offset, offset + directoryPageSize - 1);
    return [for (final r in rows) DirectoryClinic.fromRow(r)];
  }

  @override
  Future<DirectoryClinic> directoryClinic(String id) async {
    final row = await _client
        .from('directory_clinics')
        .select(_directoryColumns)
        .eq('id', id)
        .isFilter('claimed_by', null)
        .maybeSingle();
    if (row == null) {
      throw const AppException('not_found', 'Klinik tidak ditemukan.');
    }
    return DirectoryClinic.fromRow(row);
  }

  @override
  Future<List<Review>> reviews(String clinicId, {int offset = 0}) async {
    final rows = await _client
        .from('reviews')
        .select('id, rating, body, reviewer_name, reply, posted_on')
        .eq('clinic_id', clinicId)
        .order('posted_on', ascending: false)
        .order('id')
        .range(offset, offset + reviewPageSize - 1);
    return [for (final r in rows) Review.fromRow(r)];
  }
}
