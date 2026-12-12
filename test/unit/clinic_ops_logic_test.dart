import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/errors.dart';
import 'package:klinikku/core/ops_logic.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('normalizeCode', () {
    test('huruf kecil, spasi, tab, dan tanda hubung dirapikan', () {
      expect(normalizeCode(' abcd 2345 '), 'ABCD2345');
      expect(normalizeCode('k7m2-qxab'), 'K7M2QXAB');
      expect(normalizeCode('\tab\ncd  '), 'ABCD');
      expect(normalizeCode(''), '');
    });
  });

  group('tautan kontak dari angka saja', () {
    test('tel mempertahankan satu + di depan dan membuang sisanya', () {
      expect(contactTelUri('0812-3456 7890')?.toString(), 'tel:081234567890');
      expect(contactTelUri('+62 812 3456 7890')?.toString(), 'tel:+6281234567890');
    });

    test('wa.me memakai kode negara 62 tanpa 0 atau +', () {
      expect(whatsAppUri('081234567890')?.toString(), 'https://wa.me/6281234567890');
      expect(whatsAppUri('+6281234567890')?.toString(), 'https://wa.me/6281234567890');
      expect(whatsAppUri('6281234567890')?.toString(), 'https://wa.me/6281234567890');
    });

    test('isian berbahaya tidak pernah masuk ke URI', () {
      final u = whatsAppUri('0812345678?text=halo&x=1#a/../b')!;
      expect(u.toString(), 'https://wa.me/628123456781');
      expect(u.host, 'wa.me');
      expect(u.hasQuery, isFalse);
      expect(u.hasFragment, isFalse);
      final t = contactTelUri('0812345678;ATD+1')!;
      expect(t.toString(), matches(RegExp(r'^tel:\+?[0-9]+$')));
    });

    test('nomor tidak masuk akal atau kosong menghasilkan null', () {
      expect(contactTelUri(null), isNull);
      expect(contactTelUri('abc'), isNull);
      expect(whatsAppUri('123'), isNull);
      expect(whatsAppUri('1' * 20), isNull);
    });
  });

  group('walkInResult', () {
    test('null bukan keberhasilan: kode pasien salah dipetakan ke patient_code_invalid', () {
      expect(
        () => walkInResult(null, hadPatientCode: true),
        throwsA(isA<AppException>().having((e) => e.code, 'code', 'patient_code_invalid')),
      );
    });

    test('null tanpa kode pasien tetap galat (tidak pernah dianggap berhasil)', () {
      expect(() => walkInResult(null, hadPatientCode: false), throwsA(isA<AppException>()));
    });

    test('id teks dikembalikan apa adanya', () {
      expect(walkInResult('abc-123', hadPatientCode: true), 'abc-123');
    });

    test('bentuk lain (bukan teks) ditolak', () {
      expect(() => walkInResult(42, hadPatientCode: false), throwsA(isA<AppException>()));
    });
  });

  group('tidak hadir', () {
    final starts = DateTime.utc(2026, 12, 11, 3);
    test('baru boleh 30 menit setelah jam mulai', () {
      expect(canMarkNoShow(starts, starts.add(const Duration(minutes: 29, seconds: 59))), isFalse);
      expect(canMarkNoShow(starts, starts.add(const Duration(minutes: 30))), isTrue);
    });
  });

  group('batas hari WIB', () {
    test('hari WIB 11 Desember = 10 Desember 17.00 UTC sampai 11 Desember 17.00 UTC', () {
      final b = wibDayBoundsUtc(DateTime.utc(2026, 12, 11));
      expect(b.start, DateTime.utc(2026, 12, 10, 17));
      expect(b.end, DateTime.utc(2026, 12, 11, 17));
    });
  });

  group('rincian tagihan', () {
    test('total pratinjau = jumlah harga kali jumlah', () {
      expect(
        draftTotal([
          const DraftLine(name: 'Konsultasi', price: 150000, qty: 1),
          const DraftLine(name: 'Obat', price: 20000, qty: 2),
        ]),
        190000,
      );
    });

    test('validasi meniru server: 1..30 baris, harga 0..100 juta, jumlah 1..1000, nama 1..100', () {
      const ok = DraftLine(name: 'A', price: 0, qty: 1);
      expect(validateDraft([ok]), isNull);
      expect(validateDraft([]), isNotNull);
      expect(validateDraft([for (var i = 0; i < 31; i++) ok]), isNotNull);
      expect(validateDraft([for (var i = 0; i < 30; i++) ok]), isNull);
      expect(validateDraft([const DraftLine(name: ' ', price: 1, qty: 1)]), isNotNull);
      expect(validateDraft([DraftLine(name: 'x' * 101, price: 1, qty: 1)]), isNotNull);
      expect(validateDraft([const DraftLine(name: 'A', price: -1, qty: 1)]), isNotNull);
      expect(validateDraft([const DraftLine(name: 'A', price: 100000001, qty: 1)]), isNotNull);
      expect(validateDraft([const DraftLine(name: 'A', price: 1, qty: 0)]), isNotNull);
      expect(validateDraft([const DraftLine(name: 'A', price: 1, qty: 1001)]), isNotNull);
    });

    test('payload ke server hanya name, price, qty (tanpa total dari klien)', () {
      final json = draftToJson([const DraftLine(name: '  Obat  batuk ', price: 20000, qty: 2)]);
      expect(json, [
        {'name': 'Obat batuk', 'price': 20000, 'qty': 2},
      ]);
    });
  });

  group('kode galat baru', () {
    test('semua kode operasional klinik punya pesan Indonesia', () {
      const codes = [
        'forbidden',
        'not_found',
        'invalid_transition',
        'not_today',
        'too_early',
        'has_conflicts',
        'invalid_date',
        'invalid_payload',
        'patient_code_invalid',
        'too_many_attempts',
        'invalid_items',
        'invoice_exists',
        'invalid_method',
        'reason_required',
        'reason_too_short',
        'service_limit',
        'invalid_name',
        'invalid_phone',
        'not_bookable',
        'service_duplicate',
        'invalid_service',
        'invalid_code',
      ];
      for (final c in codes) {
        final e = businessError(c);
        expect(e.message, isNot('Terjadi kesalahan. Coba lagi.'), reason: c);
      }
    });

    test('nama layanan kembar (23505) dan melanggar batas (23514) dipetakan', () {
      final dup = toAppException(const PostgrestException(
        message: 'duplicate key value violates unique constraint "services_clinic_name_key"',
        code: '23505',
      ));
      expect(dup.code, 'service_duplicate');
      final bad = toAppException(const PostgrestException(
        message: 'new row for relation "services" violates check constraint "services_name_raw_length"',
        code: '23514',
      ));
      expect(bad.code, 'invalid_service');
      // Pelanggaran di tabel lain tetap memakai pesan umum.
      final other = toAppException(const PostgrestException(
        message: 'duplicate key value violates unique constraint "appointments_booking_code_key"',
        code: '23505',
      ));
      expect(other.code, 'unknown');
    });
  });
}
