import '../core/csv.dart';

/// Satu baris laporan klinik: angka agregat satu dokter (tanpa data pasien).
class ReportRow {
  final String doctorId;
  final String doctorName;
  final int total;
  final int completed;
  final int cancelled;
  final int noShow;
  final int paidTotal;
  const ReportRow({
    required this.doctorId,
    required this.doctorName,
    required this.total,
    required this.completed,
    required this.cancelled,
    required this.noShow,
    required this.paidTotal,
  });

  /// Janji yang belum berakhir (terkonfirmasi, sudah check-in, atau sedang diperiksa): total dikurangi yang selesai,
  /// dibatalkan, dan tidak hadir. Supaya angka-angka pada laporan tampak menjumlah.
  int get pending => total - completed - cancelled - noShow;

  factory ReportRow.fromJson(Map<String, dynamic> j) => ReportRow(
    doctorId: j['doctor_id'] as String,
    doctorName: j['doctor_name'] as String,
    total: (j['total'] as num).toInt(),
    completed: (j['completed'] as num).toInt(),
    cancelled: (j['cancelled'] as num).toInt(),
    noShow: (j['no_show'] as num).toInt(),
    paidTotal: (j['paid_total'] as num).toInt(),
  );
}

/// Jumlah seluruh dokter.
ReportRow reportTotals(List<ReportRow> rows) => ReportRow(
  doctorId: '',
  doctorName: 'Total',
  total: rows.fold(0, (a, r) => a + r.total),
  completed: rows.fold(0, (a, r) => a + r.completed),
  cancelled: rows.fold(0, (a, r) => a + r.cancelled),
  noShow: rows.fold(0, (a, r) => a + r.noShow),
  paidTotal: rows.fold(0, (a, r) => a + r.paidTotal),
);

/// CSV laporan: satu baris per dokter lalu baris total. Hanya angka dan nama dokter.
String reportCsv(List<ReportRow> rows) => toCsv([
  ['Dokter', 'Total janji', 'Selesai', 'Dibatalkan', 'Tidak hadir', 'Belum selesai', 'Pendapatan lunas (Rp)'],
  for (final r in [...rows, reportTotals(rows)]) [r.doctorName, r.total, r.completed, r.cancelled, r.noShow, r.pending, r.paidTotal],
]);
