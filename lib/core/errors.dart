import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Galat yang aman ditampilkan ke pengguna (bahasa Indonesia).
class AppException implements Exception {
  final String code;
  final String message;
  const AppException(this.code, this.message);

  @override
  String toString() => 'AppException($code)';
}

const _generic = 'Terjadi kesalahan. Coba lagi.';

/// Kode galat bisnis dari database (errcode P0001) -> pesan.
const _businessMessages = {
  'slot_taken': 'Jam ini baru saja diambil. Pilih jam lain.',
  'consent_required': 'Persetujuan pemrosesan data kesehatan diperlukan untuk melanjutkan.',
  'invalid_name': 'Nama harus 2 sampai 100 karakter.',
  'invalid_phone': 'Nomor telepon tidak valid.',
  // Pendaftaran klinik dan dokter (Task 6).
  'forbidden': 'Anda tidak memiliki izin untuk tindakan ini. Periksa akun Anda atau lengkapi profil.',
  'not_found': 'Data tidak ditemukan.',
  'account_in_use': 'Akun ini sudah dipakai sebagai akun pasien, dokter, atau klinik. Gunakan akun mitra terpisah.',
  'invalid_transition': 'Tindakan ini tidak bisa dilakukan pada status sekarang.',
  'invalid_payload': 'Isian tidak valid.',
  'incomplete': 'Data belum lengkap. Lengkapi semua langkah sebelum mengajukan.',
  'invalid_clinic_name': 'Nama klinik harus 3 sampai 120 karakter.',
  'invalid_kind': 'Pilih jenis klinik.',
  'invalid_address': 'Alamat harus 5 sampai 300 karakter.',
  'invalid_district': 'Pilih kecamatan di Kota Medan.',
  'invalid_location': 'Titik koordinat tidak valid.',
  'invalid_date': 'Tanggal tidak valid.',
  'invalid_license': 'Nomor izin tidak valid.',
  'invalid_nib': 'NIB harus 13 angka.',
  'invalid_pj_name': 'Nama penanggung jawab tidak valid.',
  'invalid_sip': 'Nomor SIP tidak valid.',
  'invalid_contact_name': 'Nama penanggung jawab akun tidak valid.',
  'license_expired': 'Izin klinik sudah kedaluwarsa.',
  'sip_expired': 'SIP sudah kedaluwarsa.',
  'declaration_required': 'Centang pernyataan bahwa data benar.',
  'license_in_use': 'Nomor izin ini sudah dipakai klinik lain.',
  'nib_in_use': 'NIB ini sudah dipakai klinik lain.',
  'change_pending': 'Masih ada usulan perubahan yang menunggu pemeriksaan admin.',
  'invalid_doctor_name': 'Nama dokter harus 3 sampai 120 karakter.',
  'invalid_specialty': 'Pilih spesialisasi.',
  'invalid_fee': 'Tarif tidak valid.',
  'invalid_duration': 'Durasi slot harus 5 sampai 120 menit.',
  'invalid_bio': 'Profil dokter maksimal 2000 karakter.',
  'invalid_email': 'Email tidak valid.',
  'doctor_linked': 'Dokter ini sudah terhubung ke akunnya.',
  'invite_invalid': 'Kode undangan salah, sudah dipakai, kedaluwarsa, atau bukan untuk email akun ini.',
  // Kode undangan dokter (dikunci 1 jam) dan kode pasien di klinik (dikunci 10 menit).
  'too_many_attempts': 'Terlalu banyak percobaan kode yang salah. Tunggu beberapa saat (paling lama satu jam), lalu coba lagi.',
  // Panel admin (Task 7).
  'checks_incomplete':
      'Pemeriksaan belum lengkap. Centang keempat pemeriksaan dan isi sumber nomor telepon dari luar formulir '
      '(bukan nomor yang tertulis di formulir).',
  'reason_required': 'Alasan wajib diisi.',
  'invalid_decision': 'Keputusan tidak dikenal.',
  'invalid_target': 'Sasaran catatan tidak dikenal.',
  // Booking, jadwal, dan antrean (Task 8).
  'slot_invalid': 'Jam ini tidak tersedia. Pilih jam dari daftar slot.',
  'not_bookable': 'Dokter atau klinik ini sedang tidak menerima janji.',
  'limit_active': 'Anda sudah punya 3 janji mendatang. Selesaikan atau batalkan salah satunya dulu.',
  'limit_daily': 'Anda sudah punya janji di klinik ini pada hari yang sama.',
  'too_late': 'Janji hanya bisa dibatalkan atau diubah paling lambat 2 jam sebelum mulai.',
  'reschedule_limit': 'Jadwal janji ini sudah diubah 2 kali.',
  'invalid_complaint': 'Keluhan maksimal 1000 karakter.',
  'patient_code_invalid': 'Kode pasien salah, sudah dipakai, atau lewat 10 menit. Minta pasien membuat kode baru.',
  'not_today': 'Kode booking ini bukan untuk janji hari ini.',
  'too_early': 'Tidak hadir baru bisa ditandai 30 menit setelah jam janji.',
  'still_in_progress': 'Masih ada pasien yang sedang diperiksa.',
  'has_conflicts': 'Ada janji pada tanggal cuti. Periksa daftarnya lalu konfirmasi pembatalan.',
  'invalid_schedule': 'Jadwal tidak valid. Gunakan jam HH:MM dan jam mulai sebelum jam selesai.',
  'schedule_overlap': 'Ada sesi yang bertumpuk pada hari yang sama.',
  // Rekam medis dan tagihan (Task 9).
  'assessment_required': 'Diagnosis wajib diisi.',
  'already_completed': 'Rekam medis untuk kunjungan ini sudah dikirim.',
  'addendum_limit': 'Catatan tambahan untuk rekam medis ini sudah mencapai batas 20.',
  'invalid_items': 'Rincian tagihan tidak valid. Isi 1 sampai 30 baris; harga bulat 0 atau lebih, jumlah minimal 1.',
  'invoice_exists': 'Kunjungan ini sudah punya tagihan. Batalkan tagihan lama dulu bila perlu membuat ulang.',
  'invalid_method': 'Pilih metode pembayaran: tunai, transfer, QRIS, atau debit.',
  'reason_too_short': 'Alasan minimal 5 karakter.',
  'service_limit': 'Daftar layanan sudah mencapai batas 200. Nonaktifkan atau ubah layanan yang ada.',
  // Operasional klinik (Task 11).
  'service_duplicate': 'Sudah ada layanan dengan nama itu. Gunakan nama lain atau ubah layanan yang ada.',
  'invalid_service': 'Nama layanan harus 2 sampai 100 karakter tanpa baris baru, dan harga 0 sampai 100.000.000.',
  'invalid_code': 'Kode booking belum diisi atau tidak valid.',
  // Ulasan, laporan, dan balasan (Task 13).
  'not_completed': 'Ulasan hanya bisa ditulis setelah kunjungan selesai.',
  'review_closed': 'Waktu menulis ulasan sudah lewat (30 hari setelah kunjungan).',
  'already_reviewed': 'Anda sudah menulis ulasan untuk kunjungan ini.',
  'invalid_rating': 'Pilih bintang 1 sampai 5.',
  'invalid_review': 'Ulasan maksimal 1000 karakter dan tidak boleh berisi karakter khusus.',
  'invalid_reply': 'Balasan harus diisi, maksimal 1000 karakter.',
  'already_replied': 'Ulasan ini sudah Anda balas. Balasan tidak bisa diubah.',
  'invalid_reason': 'Alasan laporan harus 5 sampai 500 karakter.',
  'already_reported': 'Anda sudah melaporkan ini dan laporannya masih diperiksa.',
  'too_many_reports': 'Batas laporan hari ini sudah tercapai (10). Coba lagi besok.',
  'invalid_action': 'Tindakan tidak sesuai dengan laporan ini.',
  // Laporan klinik (Task 14).
  'range_too_long': 'Rentang laporan terlalu panjang. Pilih paling lama 366 hari.',
  'conflict': 'Terjadi bentrok, coba lagi.',
  'invalid_range': 'Rentang tanggal tidak valid. Tanggal awal harus sebelum atau sama dengan tanggal akhir.',
};

/// Galat bisnis yang dikenal berdasarkan kodenya (pesan bahasa Indonesia).
AppException businessError(String code) => AppException(code, _businessMessages[code] ?? _generic);

/// Kode galat Supabase Auth -> pesan.
const _authMessages = {
  'otp_expired': 'Kode salah atau sudah kedaluwarsa.',
  'invalid_credentials': 'Email atau password salah.',
  'email_not_confirmed': 'Email belum diverifikasi.',
  'weak_password': 'Password terlalu lemah. Gunakan minimal 12 karakter.',
  'insufficient_aal': 'Akun ini memakai authenticator. Isi kode authenticator, lalu minta kode email baru.',
  'same_password': 'Password baru harus berbeda dari yang lama.',
  'mfa_verification_failed': 'Kode authenticator salah.',
  'over_email_send_rate_limit': 'Terlalu sering meminta kode. Tunggu sebentar lalu coba lagi.',
  'over_request_rate_limit': 'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.',
};

/// Mengubah galat apa pun menjadi [AppException]. Teks asli tidak pernah diteruskan.
AppException toAppException(Object error) {
  if (error is AppException) return error;
  if (error is SocketException) return const AppException('offline', 'Tidak ada koneksi internet.');
  if (error is PostgrestException && error.code == 'P0001') {
    final known = _businessMessages[error.message];
    if (known != null) return AppException(error.message, known);
  }
  // Deadlock (40P01) atau kegagalan serialisasi (40001): aman diulang.
  if (error is PostgrestException && (error.code == '40P01' || error.code == '40001')) {
    return businessError('conflict');
  }
  if (error is PostgrestException && error.code == '23505' && error.message.contains('services_clinic_name_key')) {
    return businessError('service_duplicate');
  }
  if (error is PostgrestException && error.code == '23514' && error.message.contains('"services"')) {
    return businessError('invalid_service');
  }
  if (error is AuthException) {
    final known = _authMessages[error.code];
    if (known != null) return AppException(error.code!, known);
  }
  return const AppException('unknown', _generic);
}
