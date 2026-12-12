import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/wib.dart';

void main() {
  // (instan, jam WIB, tanggal WIB, hari ISO WIB)
  final cases = <(DateTime, String, String, int)>[
    (DateTime.utc(2026, 12, 10, 16, 59, 59), '23.59', '10 Desember 2026', 4),
    (DateTime.utc(2026, 12, 10, 17), '00.00', '11 Desember 2026', 5),
    (DateTime.utc(2026, 12, 10, 17, 30), '00.30', '11 Desember 2026', 5),
    (DateTime.utc(2026, 12, 31, 16, 59, 59), '23.59', '31 Desember 2026', 4),
    (DateTime.utc(2026, 12, 31, 17), '00.00', '1 Januari 2027', 5),
    // Minggu 13 Des 2026 -> Senin 14 Des 2026 pada batas hari WIB.
    (DateTime.utc(2026, 12, 13, 16, 59, 59), '23.59', '13 Desember 2026', 7),
    (DateTime.utc(2026, 12, 13, 17), '00.00', '14 Desember 2026', 1),
  ];

  for (final (instant, time, date, weekday) in cases) {
    test('$instant -> $date $time WIB, hari $weekday', () {
      expect(formatWibTime(instant), time);
      expect(formatWibDate(instant), date);
      expect(wibIsoWeekday(instant), weekday);
    });
  }

  test('toWib menggeser tepat 7 jam', () {
    final w = toWib(DateTime.utc(2026, 12, 10, 17, 30));
    expect((w.day, w.hour, w.minute), (11, 0, 30));
  });

  group('input bukan UTC diubah ke UTC lebih dulu', () {
    // Instan yang sama (17.30 UTC) ditulis dengan offset berbeda.
    final same = {
      '+07:00': '2026-12-11T00:30:00+07:00',
      '+09:00': '2026-12-11T02:30:00+09:00',
      '-05:00': '2026-12-10T12:30:00-05:00',
      'Z': '2026-12-10T17:30:00Z',
    };
    same.forEach((offset, text) {
      test('offset $offset', () {
        final parsed = DateTime.parse(text);
        expect(formatWibTime(parsed), '00.30');
        expect(formatWibDate(parsed), '11 Desember 2026');
        expect(wibIsoWeekday(parsed), 5);
      });
    });

    test('DateTime lokal perangkat (toLocal)', () {
      final local = DateTime.utc(2026, 12, 10, 17, 30).toLocal();
      expect(local.isUtc, isFalse);
      expect(formatWibTime(local), '00.30');
      expect(formatWibDate(local), '11 Desember 2026');
    });

    test('DateTime tanpa zona dianggap waktu lokal perangkat, bukan UTC', () {
      final naive = DateTime(2026, 12, 11, 0, 30);
      expect(formatWibTime(naive), formatWibTime(naive.toUtc()));
    });
  });
}
