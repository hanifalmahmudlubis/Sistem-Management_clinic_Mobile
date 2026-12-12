import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/logic.dart';
import 'package:klinikku/core/validators.dart';

void main() {
  test('summarizeSchedule menggabungkan hari berurutan dengan jam sama', () {
    const a = DaySchedule('08:00', '20:00'), b = DaySchedule('13:00', '17:00');
    expect(summarizeSchedule({for (var d = 1; d <= 7; d++) '$d': a}), 'Sen–Min 08:00–20:00');
    expect(summarizeSchedule({'1': b, '3': b}), 'Sen, Rab 13:00–17:00');
    expect(summarizeSchedule({'1': a, '2': a, '6': b}), 'Sen, Sel 08:00–20:00 · Sab 13:00–17:00');
    expect(summarizeSchedule({}), 'Belum ada jadwal');
  });

  group('tagihan', () {
    test('total = jumlah harga x qty', () {
      const items = [InvoiceItem(name: 'Konsultasi', price: 50000), InvoiceItem(name: 'Obat', price: 12500, qty: 3)];
      expect(invoiceTotal(items), 87500);
      expect(invoiceTotal(const []), 0);
    });

    test('validasi item', () {
      expect(validateInvoiceItems(const []), isNotNull);
      expect(validateInvoiceItems(const [InvoiceItem(name: ' ', price: 1)]), isNotNull);
      expect(validateInvoiceItems(const [InvoiceItem(name: 'A', price: -1)]), isNotNull);
      expect(validateInvoiceItems(const [InvoiceItem(name: 'A', price: 1, qty: 0)]), isNotNull);
      expect(validateInvoiceItems(const [InvoiceItem(name: 'A', price: 0)]), isNull);
    });
  });

  test('umur dihitung dari ulang tahun', () {
    expect(ageOn(DateTime(2000, 12, 11), DateTime(2026, 12, 10)), 25);
    expect(ageOn(DateTime(2000, 12, 10), DateTime(2026, 12, 10)), 26);
    expect(ageOn(null, DateTime(2026)), isNull);
  });

  test('validator email dan telepon', () {
    expect(V.email('a@b.co'), isNull);
    expect(V.email('salah'), isNotNull);
    expect(V.phone('0812-3456-7890'), isNull);
  });
}
