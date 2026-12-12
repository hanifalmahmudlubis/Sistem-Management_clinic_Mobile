import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/errors.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('toAppException', () {
    test('slot_taken dipetakan ke pesan Indonesia', () {
      final e = toAppException(const PostgrestException(message: 'slot_taken', code: 'P0001'));
      expect(e.code, 'slot_taken');
      expect(e.message, 'Jam ini baru saja diambil. Pilih jam lain.');
    });

    test('deadlock dan kegagalan serialisasi dipetakan ke pesan bentrok', () {
      for (final code in ['40P01', '40001']) {
        final e = toAppException(PostgrestException(message: 'deadlock detected', code: code));
        expect(e.code, 'conflict');
        expect(e.message, 'Terjadi bentrok, coba lagi.');
      }
    });

    test('SocketException dipetakan ke pesan tanpa koneksi', () {
      final e = toAppException(const SocketException('Failed host lookup'));
      expect(e.message, 'Tidak ada koneksi internet.');
    });

    test('galat tak dikenal tidak membocorkan teks asli', () {
      final e = toAppException(StateError('rahasia internal 123'));
      expect(e.message, 'Terjadi kesalahan. Coba lagi.');
      expect(e.message, isNot(contains('rahasia')));
    });

    test('kode bisnis tak dikenal dari database juga memakai pesan umum', () {
      final e = toAppException(const PostgrestException(message: 'relation x does not exist', code: '42P01'));
      expect(e.message, 'Terjadi kesalahan. Coba lagi.');
    });
  });

  group('kode galat panel admin', () {
    const expected = {
      'checks_incomplete': 'Pemeriksaan belum lengkap',
      'reason_required': 'Alasan wajib diisi',
      'invalid_decision': 'Keputusan tidak dikenal',
      'invalid_target': 'Sasaran catatan tidak dikenal',
      'license_expired': 'Izin klinik sudah kedaluwarsa.',
      'sip_expired': 'SIP sudah kedaluwarsa.',
      'invalid_transition': 'Tindakan ini tidak bisa dilakukan pada status sekarang.',
      'forbidden': 'Anda tidak memiliki izin',
      'account_in_use': 'Akun ini sudah dipakai',
      'license_in_use': 'Nomor izin ini sudah dipakai klinik lain.',
      'nib_in_use': 'NIB ini sudah dipakai klinik lain.',
      'not_found': 'Data tidak ditemukan.',
    };
    expected.forEach((code, start) {
      test('$code dipetakan ke pesan Indonesia', () {
        final e = toAppException(PostgrestException(message: code, code: 'P0001'));
        expect(e.code, code);
        expect(e.message, startsWith(start));
      });
    });
  });

  group('kode galat booking dan antrean', () {
    const expected = {
      'slot_taken': 'Jam ini baru saja diambil',
      'slot_invalid': 'Jam ini tidak tersedia',
      'not_bookable': 'Dokter atau klinik ini sedang tidak menerima janji',
      'limit_active': 'Anda sudah punya 3 janji mendatang',
      'limit_daily': 'Anda sudah punya janji di klinik ini',
      'too_late': 'Janji hanya bisa dibatalkan atau diubah paling lambat 2 jam',
      'reschedule_limit': 'Jadwal janji ini sudah diubah 2 kali',
      'invalid_complaint': 'Keluhan maksimal 1000 karakter',
      'patient_code_invalid': 'Kode pasien salah',
      'not_today': 'Kode booking ini bukan untuk janji hari ini',
      'too_early': 'Tidak hadir baru bisa ditandai 30 menit',
      'still_in_progress': 'Masih ada pasien yang sedang diperiksa',
      'has_conflicts': 'Ada janji pada tanggal cuti',
      'invalid_schedule': 'Jadwal tidak valid',
      'schedule_overlap': 'Ada sesi yang bertumpuk',
      // Dipakai kode undangan dokter (1 jam) dan kode pasien di klinik (10 menit).
      'too_many_attempts': 'Terlalu banyak percobaan kode yang salah. Tunggu beberapa saat',
    };
    expected.forEach((code, start) {
      test('$code dipetakan ke pesan Indonesia', () {
        final e = toAppException(PostgrestException(message: code, code: 'P0001'));
        expect(e.code, code);
        expect(e.message, startsWith(start));
      });
    });

    test('galat database selain P0001 (mis. bentrok jadwal 23P01) tidak membocorkan teks asli', () {
      final e = toAppException(const PostgrestException(
          message: 'conflicting key value violates exclusion constraint "appointments_no_overlap"', code: '23P01'));
      expect(e.code, 'unknown');
      expect(e.message, 'Terjadi kesalahan. Coba lagi.');
    });
  });

  group('kode galat rekam medis dan tagihan', () {
    const expected = {
      'assessment_required': 'Diagnosis wajib diisi.',
      'already_completed': 'Rekam medis untuk kunjungan ini sudah dikirim.',
      'addendum_limit': 'Catatan tambahan untuk rekam medis ini sudah mencapai batas 20.',
      'invalid_items': 'Rincian tagihan tidak valid',
      'invoice_exists': 'Kunjungan ini sudah punya tagihan',
      'invalid_method': 'Pilih metode pembayaran',
      'reason_too_short': 'Alasan minimal 5 karakter.',
      'service_limit': 'Daftar layanan sudah mencapai batas 200',
    };
    expected.forEach((code, start) {
      test('$code dipetakan ke pesan Indonesia', () {
        final e = toAppException(PostgrestException(message: code, code: 'P0001'));
        expect(e.code, code);
        expect(e.message, startsWith(start));
      });
    });

    test('galat unik database (23505) tidak membocorkan nama indeks tagihan', () {
      final e = toAppException(const PostgrestException(
          message: 'duplicate key value violates unique constraint "invoices_number_key"', code: '23505'));
      expect(e.code, 'unknown');
      expect(e.message, 'Terjadi kesalahan. Coba lagi.');
    });
  });

  group('kode galat ulasan dan laporan', () {
    const expected = {
      'not_completed': 'Ulasan hanya bisa ditulis setelah kunjungan selesai.',
      'review_closed': 'Waktu menulis ulasan sudah lewat',
      'already_reviewed': 'Anda sudah menulis ulasan',
      'invalid_rating': 'Pilih bintang 1 sampai 5.',
      'invalid_review': 'Ulasan maksimal 1000 karakter',
      'invalid_reply': 'Balasan harus diisi',
      'already_replied': 'Ulasan ini sudah Anda balas.',
      'invalid_reason': 'Alasan laporan harus 5 sampai 500 karakter.',
      'already_reported': 'Anda sudah melaporkan ini',
      'too_many_reports': 'Batas laporan hari ini sudah tercapai',
      'invalid_action': 'Tindakan tidak sesuai',
      'range_too_long': 'Rentang laporan terlalu panjang. Pilih paling lama 366 hari.',
      'invalid_range': 'Rentang tanggal tidak valid.',
    };
    expected.forEach((code, start) {
      test('$code dipetakan ke pesan Indonesia', () {
        final e = toAppException(PostgrestException(message: code, code: 'P0001'));
        expect(e.code, code);
        expect(e.message, startsWith(start));
      });
    });

    test('penolakan hak tabel (42501) tidak membocorkan teks asli', () {
      final e = toAppException(const PostgrestException(message: 'permission denied for table reviews', code: '42501'));
      expect(e.message, 'Terjadi kesalahan. Coba lagi.');
    });
  });
}
