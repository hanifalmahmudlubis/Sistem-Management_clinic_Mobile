import 'dart:async';

import 'package:klinikku/core/errors.dart';
import 'package:klinikku/data/catalog_repository.dart';
import 'package:klinikku/models/clinic.dart';
import 'package:klinikku/models/review.dart';
import 'package:klinikku/models/doctor.dart';

const fakeClinic = ClinicSummary(
  id: 'c1',
  name: 'Klinik Sehat Medan',
  kind: 'utama',
  address: 'Jl. Gatot Subroto No. 1',
  district: 'Medan Petisah',
  phone: '+62611234567',
  lat: 3.58,
  lng: 98.65,
  openToday: true,
  ratingAvg: 4.5,
  ratingCount: 12,
  specialties: ['Umum', 'Anak'],
  openingHours: OpeningHours({
    1: [TimeRange('08:00', '12:00')],
    2: [TimeRange('08:00', '12:00')],
    3: [TimeRange('08:00', '12:00')],
    4: [TimeRange('08:00', '12:00')],
    5: [TimeRange('08:00', '12:00')],
    6: [TimeRange('08:00', '12:00')],
    7: [TimeRange('08:00', '12:00')],
  }),
);

const fakeDirectory = DirectoryClinic(
  id: 'd1',
  name: 'Klinik Harapan',
  lat: 3.6,
  lng: 98.7,
  district: 'Medan Timur',
);

/// Repositori katalog palsu. Atur [failNext] untuk galat sekali, atau [gate] untuk menahan jawaban pencarian.
class FakeCatalogRepository implements CatalogRepository {
  List<ClinicSummary> clinics = [fakeClinic];
  List<DirectoryClinic> directoryEntries = [fakeDirectory];
  final searches = <ClinicFilter>[];
  final searchOffsets = <int>[];
  final directoryCalls = <({String query, int offset})>[];
  bool notFound = false;
  DirectoryClinic directoryDetail = fakeDirectory;
  List<Doctor>? doctors; // null = satu dokter bawaan
  int failNext = 0;
  Future<void> Function(ClinicFilter f)? gate;
  Future<void>? specialtiesGate;
  List<Review> reviewList = const [];
  final reviewOffsets = <int>[];
  Object? reviewsError;

  void _maybeFail() {
    if (notFound) {
      throw const AppException('not_found', 'Klinik tidak ditemukan.');
    }
    if (failNext > 0) {
      failNext--;
      throw const AppException('offline', 'Tidak ada koneksi internet.');
    }
  }

  @override
  Future<List<ClinicSummary>> search(ClinicFilter f, {int offset = 0}) async {
    searches.add(f);
    searchOffsets.add(offset);
    await gate?.call(f);
    _maybeFail();
    return offset == 0 ? clinics : const [];
  }

  @override
  Future<ClinicDetail> clinic(String id) async {
    _maybeFail();
    return ClinicDetail(
      id: fakeClinic.id,
      name: fakeClinic.name,
      kind: fakeClinic.kind,
      address: fakeClinic.address,
      district: fakeClinic.district,
      lat: fakeClinic.lat,
      lng: fakeClinic.lng,
      phone: fakeClinic.phone,
      description: 'Klinik keluarga.',
      openingHours: fakeClinic.openingHours,
      ratingAvg: 4.5,
      ratingCount: 12,
      doctors:
          doctors ??
          const [
            Doctor(
              id: 'dr1',
              name: 'dr. Ani Lubis',
              specialty: 'Umum',
              fee: 75000,
              sessions: [
                DoctorSession(weekday: 1, range: TimeRange('08:00', '12:00')),
              ],
            ),
          ],
    );
  }

  @override
  Future<List<Specialty>> specialties() async {
    await specialtiesGate;
    return const [
      Specialty(id: 1, name: 'Umum'),
      Specialty(id: 2, name: 'Anak'),
    ];
  }

  @override
  Future<List<DirectoryClinic>> directory({
    String query = '',
    int offset = 0,
  }) async {
    directoryCalls.add((query: query, offset: offset));
    _maybeFail();
    return directoryEntries.skip(offset).take(directoryPageSize).toList();
  }

  @override
  Future<List<Review>> reviews(String clinicId, {int offset = 0}) async {
    reviewOffsets.add(offset);
    final e = reviewsError;
    if (e != null) throw e;
    return reviewList.skip(offset).take(reviewPageSize).toList();
  }

  @override
  Future<DirectoryClinic> directoryClinic(String id) async {
    _maybeFail();
    return directoryDetail;
  }
}
