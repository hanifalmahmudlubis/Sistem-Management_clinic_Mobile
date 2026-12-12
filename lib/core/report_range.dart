import 'errors.dart';

/// Rentang cepat laporan. Semua tanggal adalah tanggal murni (UTC tengah malam) menurut hari WIB.
enum ReportPreset { today, week, thisMonth, lastMonth }

/// Batas server: maksimal 366 hari, kedua ujung termasuk.
const reportMaxDays = 366;

DateTime _d(int y, int m, int d) => DateTime.utc(y, m, d);

/// Rentang untuk [preset] bila hari ini [today] (tanggal murni).
({DateTime from, DateTime to}) presetRange(ReportPreset preset, DateTime today) => switch (preset) {
  ReportPreset.today => (from: today, to: today),
  ReportPreset.week => (from: _d(today.year, today.month, today.day - 6), to: today),
  ReportPreset.thisMonth => (from: _d(today.year, today.month, 1), to: today),
  // Hari ke-0 bulan ini = hari terakhir bulan lalu; DateTime menangani pergantian tahun.
  ReportPreset.lastMonth => (from: _d(today.year, today.month - 1, 1), to: _d(today.year, today.month, 0)),
};

/// Pemeriksaan di perangkat sebelum memanggil server (server tetap memeriksa ulang).
AppException? validateReportRange(DateTime from, DateTime to) {
  if (from.isAfter(to)) return businessError('invalid_range');
  if (to.difference(from).inDays >= reportMaxDays) return businessError('range_too_long');
  return null;
}
