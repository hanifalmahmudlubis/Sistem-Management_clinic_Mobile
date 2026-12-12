import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/validators.dart';
import 'package:klinikku/core/wib.dart';
import 'package:klinikku/features/clinic/sessions_editor.dart';
import 'package:klinikku/models/clinic.dart' show TimeRange;

void main() {
  group('NIB', () {
    test('13 angka diterima, spasi diabaikan', () {
      expect(V.nib('1234567890123'), isNull);
      expect(V.nib('1234 5678 90123'), isNull);
      expect(normalizeNib('1234 5678 90123'), '1234567890123');
    });
    test('selain 13 angka ditolak', () {
      expect(V.nib('123456789012'), 'NIB harus 13 angka');
      expect(V.nib('12345678901234'), 'NIB harus 13 angka');
      expect(V.nib('12345678901ab'), 'NIB harus 13 angka');
      expect(V.nib(''), 'NIB wajib diisi');
    });
  });

  test('telepon kantor dirapikan seperti di database', () {
    expect(normalizePhone('(061) 123-4567'), '0611234567');
    expect(V.officePhone('061-123 4567'), isNull);
    expect(V.officePhone('12ab'), 'Nomor telepon tidak valid');
  });

  test('tanggal HH-BB-TTTT', () {
    expect(parseDate('31-12-2027'), DateTime.utc(2027, 12, 31));
    expect(parseDate('31/12/2027'), DateTime.utc(2027, 12, 31));
    expect(parseDate('31-02-2027'), isNull);
    expect(parseDate('2027-12-31'), isNull);
    expect(V.date('31-02-2027'), 'Format tanggal HH-BB-TTTT');
    expect(formatDateField(DateTime.utc(2027, 1, 5)), '05-01-2027');
  });

  test('uang rupiah', () {
    expect(parseMoney('150.000'), 150000);
    expect(parseMoney('Rp 75000'), 75000);
    expect(parseMoney('0'), 0);
    expect(parseMoney('-5'), isNull);
    expect(parseMoney('12,5'), isNull);
    expect(V.money('200000000'), 'Tarif tidak valid');
  });

  test('jam', () {
    expect(parseTime('8:00'), '08:00');
    expect(parseTime('13.30'), '13:30');
    expect(parseTime('24:00'), isNull);
    expect(parseTime('08:60'), isNull);
  });

  test('sisa hari izin dihitung dari tanggal WIB', () {
    final now = DateTime.utc(2026, 12, 10, 17, 30); // 11 Desember 00.30 WIB
    expect(daysUntilWib(DateTime.utc(2026, 12, 11), now), 0);
    expect(daysUntilWib(DateTime.utc(2027, 1, 10), now), 30);
    expect(daysUntilWib(DateTime.utc(2026, 12, 10), now), -1);
  });

  test('jadwal mingguan: urutan jam dan tumpang tindih', () {
    expect(validateWeekly({1: [TimeRange('08:00', '12:00'), TimeRange('13:00', '17:00')]}), isNull);
    expect(validateWeekly({1: [TimeRange('12:00', '08:00')]}), contains('jam selesai'));
    expect(validateWeekly({2: [TimeRange('08:00', '12:00'), TimeRange('11:00', '13:00')]}), contains('tumpang tindih'));
  });
}
