/// Semua jam di aplikasi ditampilkan dalam WIB (UTC+7), apa pun zona waktu perangkat.
const _months = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

/// Mengubah waktu UTC menjadi "jam dinding" WIB (hasilnya bertanda UTC, hanya untuk dibaca bagian-bagiannya).
DateTime toWib(DateTime utc) => utc.toUtc().add(const Duration(hours: 7));

String _two(int n) => n.toString().padLeft(2, '0');

/// Contoh: `00.30`.
String formatWibTime(DateTime instant) {
  final w = toWib(instant);
  return '${_two(w.hour)}.${_two(w.minute)}';
}

/// Contoh: `11 Desember 2026`.
String formatWibDate(DateTime instant) {
  final w = toWib(instant);
  return '${w.day} ${_months[w.month - 1]} ${w.year}';
}

/// Hari ISO (1 = Senin ... 7 = Minggu) menurut WIB.
int wibIsoWeekday(DateTime instant) => toWib(instant).weekday;

const dayNames = [
  'Senin',
  'Selasa',
  'Rabu',
  'Kamis',
  'Jumat',
  'Sabtu',
  'Minggu',
];

/// Sisa hari sampai tanggal [date] (hanya tanggalnya) dihitung dari tanggal WIB saat [now].
/// 0 = berakhir hari ini, negatif = sudah lewat.
int daysUntilWib(DateTime date, DateTime now) {
  final w = toWib(now);
  return DateTime.utc(date.year, date.month, date.day).difference(DateTime.utc(w.year, w.month, w.day)).inDays;
}

/// Klinik diingatkan mulai 30 hari sebelum izinnya berakhir (spec §7).
const licenseWarningDays = 30;

/// Tanggal kalender WIB dari [instant], sebagai tanggal murni (UTC tengah malam).
DateTime wibDay(DateTime instant) {
  final w = toWib(instant);
  return DateTime.utc(w.year, w.month, w.day);
}

/// `2026-12-11` dari tanggal murni (hanya tahun, bulan, hari yang dipakai).
String isoDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

/// Kebalikan [isoDate]; null bila bukan tanggal sah.
DateTime? parseIsoDate(String? s) {
  if (s == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return null;
  final y = int.parse(s.substring(0, 4)), m = int.parse(s.substring(5, 7)), d = int.parse(s.substring(8, 10));
  final out = DateTime.utc(y, m, d);
  return out.year == y && out.month == m && out.day == d ? out : null;
}

/// Contoh: `Jumat, 11 Desember 2026`.
String formatWibDateLong(DateTime instant) => '${dayNames[wibIsoWeekday(instant) - 1]}, ${formatWibDate(instant)}';

/// Tanggal murni (UTC tengah malam) -> `11 Desember 2026`.
String formatDay(DateTime day) => '${day.day} ${_months[day.month - 1]} ${day.year}';
