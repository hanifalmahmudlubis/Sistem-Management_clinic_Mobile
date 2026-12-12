import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/report_range.dart';

void main() {
  final today = DateTime.utc(2026, 12, 11);
  test('rentang cepat menurut tanggal WIB', () {
    expect(presetRange(ReportPreset.today, today), (from: today, to: today));
    expect(presetRange(ReportPreset.week, today), (from: DateTime.utc(2026, 12, 5), to: today));
    expect(presetRange(ReportPreset.thisMonth, today), (from: DateTime.utc(2026, 12, 1), to: today));
    expect(presetRange(ReportPreset.lastMonth, today), (from: DateTime.utc(2026, 11, 1), to: DateTime.utc(2026, 11, 30)));
  });

  test('pergantian bulan dan tahun', () {
    final jan = DateTime.utc(2027, 1, 3);
    expect(presetRange(ReportPreset.week, jan), (from: DateTime.utc(2026, 12, 28), to: jan));
    expect(presetRange(ReportPreset.lastMonth, jan), (from: DateTime.utc(2026, 12, 1), to: DateTime.utc(2026, 12, 31)));
    final mar = DateTime.utc(2028, 3, 1);
    expect(presetRange(ReportPreset.lastMonth, mar), (from: DateTime.utc(2028, 2, 1), to: DateTime.utc(2028, 2, 29)));
  });

  test('validasi: urutan dan maksimal 366 hari', () {
    expect(validateReportRange(today, today), isNull);
    expect(validateReportRange(DateTime.utc(2024, 1, 1), DateTime.utc(2024, 12, 31)), isNull); // 366 hari
    expect(validateReportRange(DateTime.utc(2024, 1, 1), DateTime.utc(2025, 1, 1))?.code, 'range_too_long');
    expect(validateReportRange(DateTime.utc(2026, 12, 12), today)?.code, 'invalid_range');
  });
}
