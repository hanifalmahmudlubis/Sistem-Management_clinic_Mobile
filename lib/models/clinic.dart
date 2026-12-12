import 'doctor.dart';

/// Kecamatan di Kota Medan (sama dengan domain `medan_district` di database).
const medanDistricts = [
  'Medan Amplas',
  'Medan Area',
  'Medan Barat',
  'Medan Baru',
  'Medan Belawan',
  'Medan Deli',
  'Medan Denai',
  'Medan Helvetia',
  'Medan Johor',
  'Medan Kota',
  'Medan Labuhan',
  'Medan Maimun',
  'Medan Marelan',
  'Medan Perjuangan',
  'Medan Petisah',
  'Medan Polonia',
  'Medan Selayang',
  'Medan Sunggal',
  'Medan Tembung',
  'Medan Timur',
  'Medan Tuntungan',
];

double _num(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
double? _numOrNull(Object? v) => v == null ? null : _num(v);

class Specialty {
  final int id;
  final String name;
  const Specialty({required this.id, required this.name});

  factory Specialty.fromRow(Map<String, dynamic> r) =>
      Specialty(id: r['id'] as int, name: r['name'] as String);
}

class TimeRange {
  final String start; // "08:00"
  final String end;
  const TimeRange(this.start, this.end);

  /// Teks untuk pengguna, mis. `08.00–12.00`.
  String get label =>
      '${start.replaceAll(':', '.')}–${end.replaceAll(':', '.')}';
}

/// `opening_hours`: kunci = hari ISO (1 = Senin), nilai = daftar rentang jam WIB.
class OpeningHours {
  final Map<int, List<TimeRange>> byDay;
  const OpeningHours(this.byDay);

  factory OpeningHours.fromJson(Object? json) {
    final out = <int, List<TimeRange>>{};
    if (json is Map) {
      json.forEach((k, v) {
        final day = int.tryParse('$k');
        if (day == null || v is! List) return;
        out[day] = [
          for (final r in v)
            if (r is List && r.length == 2) TimeRange('${r[0]}', '${r[1]}'),
        ];
      });
    }
    return OpeningHours(out);
  }

  List<TimeRange> forDay(int isoDay) => byDay[isoDay] ?? const [];
}

class ClinicFilter {
  final String query;
  final String? district;
  final int? specialtyId;
  final bool openToday;
  final String sort; // 'name' | 'rating'
  const ClinicFilter({
    this.query = '',
    this.district,
    this.specialtyId,
    this.openToday = false,
    this.sort = 'name',
  });

  ClinicFilter copyWith({
    String? query,
    Object? district = _keep,
    Object? specialtyId = _keep,
    bool? openToday,
    String? sort,
  }) => ClinicFilter(
    query: query ?? this.query,
    district: identical(district, _keep) ? this.district : district as String?,
    specialtyId: identical(specialtyId, _keep)
        ? this.specialtyId
        : specialtyId as int?,
    openToday: openToday ?? this.openToday,
    sort: sort ?? this.sort,
  );

  bool get hasFilters => district != null || specialtyId != null || openToday;
}

const Object _keep = Object();

/// Satu baris hasil `search_clinics`.
class ClinicSummary {
  final String id;
  final String name;
  final String kind;
  final String address;
  final String district;
  final double? lat;
  final double? lng;
  final String? phone;
  final OpeningHours openingHours;
  final double ratingAvg;
  final int ratingCount;
  final bool openToday;
  final List<String> specialties;

  const ClinicSummary({
    required this.id,
    required this.name,
    required this.kind,
    required this.address,
    required this.district,
    this.lat,
    this.lng,
    this.phone,
    this.openingHours = const OpeningHours({}),
    this.ratingAvg = 0,
    this.ratingCount = 0,
    this.openToday = false,
    this.specialties = const [],
  });

  factory ClinicSummary.fromRow(Map<String, dynamic> r) => ClinicSummary(
    id: r['id'] as String,
    name: r['name'] as String,
    kind: r['kind'] as String,
    address: r['address'] as String,
    district: r['district'] as String,
    lat: _numOrNull(r['lat']),
    lng: _numOrNull(r['lng']),
    phone: r['phone'] as String?,
    openingHours: OpeningHours.fromJson(r['opening_hours']),
    ratingAvg: _num(r['rating_avg']),
    ratingCount: (r['rating_count'] as num?)?.toInt() ?? 0,
    openToday: r['open_today'] as bool? ?? false,
    specialties: [
      for (final s in (r['specialties'] as List? ?? const [])) '$s',
    ],
  );
}

/// Klinik dari direktori OSM (belum bergabung).
class DirectoryClinic {
  final String id;
  final String name;
  final double? lat;
  final double? lng;
  final String? district;
  const DirectoryClinic({
    required this.id,
    required this.name,
    this.lat,
    this.lng,
    this.district,
  });

  factory DirectoryClinic.fromRow(Map<String, dynamic> r) => DirectoryClinic(
    id: r['id'] as String,
    name: r['name'] as String,
    lat: _numOrNull(r['lat']),
    lng: _numOrNull(r['lng']),
    district: r['district'] as String?,
  );
}

/// Detail klinik untuk halaman klinik (tanpa data pemilik).
class ClinicDetail {
  final String id;
  final String name;
  final String kind;
  final String address;
  final String district;
  final double? lat;
  final double? lng;
  final String? phone;
  final String? description;
  final OpeningHours openingHours;
  final double ratingAvg;
  final int ratingCount;
  final List<Doctor> doctors;

  const ClinicDetail({
    required this.id,
    required this.name,
    required this.kind,
    required this.address,
    required this.district,
    this.lat,
    this.lng,
    this.phone,
    this.description,
    this.openingHours = const OpeningHours({}),
    this.ratingAvg = 0,
    this.ratingCount = 0,
    this.doctors = const [],
  });

  factory ClinicDetail.fromRow(Map<String, dynamic> r, List<Doctor> doctors) =>
      ClinicDetail(
        id: r['id'] as String,
        name: r['name'] as String,
        kind: r['kind'] as String,
        address: r['address'] as String,
        district: r['district'] as String,
        lat: _numOrNull(r['lat']),
        lng: _numOrNull(r['lng']),
        phone: r['phone'] as String?,
        description: r['description'] as String?,
        openingHours: OpeningHours.fromJson(r['opening_hours']),
        ratingAvg: _num(r['rating_avg']),
        ratingCount: (r['rating_count'] as num?)?.toInt() ?? 0,
        doctors: doctors,
      );
}
