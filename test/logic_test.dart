import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/logic.dart';
import 'package:klinikku/core/validators.dart';

void main() {
  group('slot jadwal', () {
    const morning = DaySchedule('08:00', '10:00');

    test('generateSlots membagi jam praktik sesuai durasi dan tidak melewati jam tutup', () {
      expect(generateSlots(morning, 30), ['08:00', '08:30', '09:00', '09:30']);
      expect(generateSlots(const DaySchedule('08:00', '09:10'), 30), ['08:00', '08:30']);
      expect(generateSlots(null, 30), isEmpty);
      expect(generateSlots(morning, 0), isEmpty);
    });

    test('availableSlots membuang slot terpakai', () {
      final slots = availableSlots(
        day: morning,
        slotMinutes: 30,
        date: DateTime(2026, 12, 11),
        taken: {'08:30'},
        now: DateTime(2026, 12, 10, 12),
      );
      expect(slots, ['08:00', '09:00', '09:30']);
    });

    test('availableSlots hari ini membuang jam yang sudah lewat', () {
      final slots = availableSlots(
        day: morning,
        slotMinutes: 30,
        date: DateTime(2026, 12, 10),
        taken: {},
        now: DateTime(2026, 12, 10, 8, 45),
      );
      expect(slots, ['09:00', '09:30']);
    });

    test('summarizeSchedule menggabungkan hari berurutan dengan jam sama', () {
      const a = DaySchedule('08:00', '20:00'), b = DaySchedule('13:00', '17:00');
      expect(summarizeSchedule({for (var d = 1; d <= 7; d++) '$d': a}), 'Sen–Min 08:00–20:00');
      expect(summarizeSchedule({'1': b, '3': b}), 'Sen, Rab 13:00–17:00');
      expect(summarizeSchedule({'1': a, '2': a, '6': b}), 'Sen, Sel 08:00–20:00 · Sab 13:00–17:00');
      expect(summarizeSchedule({}), 'Belum ada jadwal');
    });

    test('parseHm menolak format salah', () {
      expect(parseHm('08:30'), 510);
      expect(parseHm('8:30'), isNull);
      expect(parseHm('24:00'), isNull);
      expect(DaySchedule.fromMap({'start': 'x', 'end': '10:00'}), isNull);
    });
  });

  group('status janji', () {
    test('transisi sah sesuai tabel', () {
      expect(ApptStatus.canTransition(ApptStatus.pending, ApptStatus.confirmed), isTrue);
      expect(ApptStatus.canTransition(ApptStatus.confirmed, ApptStatus.checkedIn), isTrue);
      expect(ApptStatus.canTransition(ApptStatus.checkedIn, ApptStatus.inProgress), isTrue);
      expect(ApptStatus.canTransition(ApptStatus.inProgress, ApptStatus.completed), isTrue);
    });

    test('transisi tidak sah ditolak', () {
      expect(ApptStatus.canTransition(ApptStatus.pending, ApptStatus.completed), isFalse);
      expect(ApptStatus.canTransition(ApptStatus.completed, ApptStatus.cancelled), isFalse);
      expect(ApptStatus.canTransition(ApptStatus.cancelled, ApptStatus.confirmed), isFalse);
      expect(ApptStatus.canTransition(ApptStatus.inProgress, ApptStatus.cancelled), isFalse);
    });

    test('slot dilepas saat batal/no-show; pasien hanya batal sebelum check-in', () {
      expect(ApptStatus.holdsSlot(ApptStatus.cancelled), isFalse);
      expect(ApptStatus.holdsSlot(ApptStatus.noShow), isFalse);
      expect(ApptStatus.holdsSlot(ApptStatus.completed), isTrue);
      expect(ApptStatus.patientCanCancel(ApptStatus.confirmed), isTrue);
      expect(ApptStatus.patientCanCancel(ApptStatus.checkedIn), isFalse);
    });
  });

  group('role', () {
    test('hak akses per role', () {
      expect(Roles.isStaff(Roles.patient), isFalse);
      expect(Roles.canWriteRecords(Roles.receptionist), isFalse);
      expect(Roles.canWriteRecords(Roles.doctor), isTrue);
      expect(Roles.canBill(Roles.doctor), isFalse);
      expect(Roles.assignable.contains(Roles.owner), isFalse);
    });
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

  group('format & kode', () {
    test('nomor RM, invoice, tanggal, kunci slot', () {
      expect(formatMrn(42), 'RM-000042');
      expect(formatInvoiceNumber(DateTime(2026, 1, 5), 7), 'INV-20260105-007');
      expect(dateKey(DateTime(2026, 3, 9)), '2026-03-09');
      expect(slotKey('doc1', '2026-03-09', '08:30'), 'doc1_2026-03-09_0830');
      expect(weekdayKey(DateTime(2026, 12, 7)), '1'); // Senin
    });

    test('kode klinik 6 karakter tanpa karakter ambigu', () {
      final code = generateClinicCode(Random(1));
      expect(code, hasLength(6));
      expect(RegExp(r'[01OIL]').hasMatch(code), isFalse);
      expect(normalizeClinicCode(' ab12cd '), 'AB12CD');
    });

    test('umur dihitung dari ulang tahun', () {
      expect(ageOn(DateTime(2000, 12, 11), DateTime(2026, 12, 10)), 25);
      expect(ageOn(DateTime(2000, 12, 10), DateTime(2026, 12, 10)), 26);
      expect(ageOn(null, DateTime(2026)), isNull);
    });
  });

  group('validator', () {
    test('email, password, telepon, kode, uang', () {
      expect(V.email('a@b.co'), isNull);
      expect(V.email('salah'), isNotNull);
      expect(V.password('1234567'), isNotNull);
      expect(V.phone('0812-3456-7890'), isNull);
      expect(V.optionalPhone(''), isNull);
      expect(V.clinicCode('ABC12'), isNotNull);
      expect(V.money('150.000'), isNull);
      expect(parseMoney('150.000'), 150000);
      expect(V.money('-5'), isNotNull);
    });
  });
}
