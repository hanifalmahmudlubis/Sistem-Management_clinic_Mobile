// Validator form. Mengembalikan pesan error (bahasa Indonesia) atau null.
class V {
  static String? required(String? v, [String label = 'Kolom ini']) => (v == null || v.trim().isEmpty) ? '$label wajib diisi' : null;

  static String? email(String? v) {
    if (v == null || v.trim().isEmpty) return 'Email wajib diisi';
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$').hasMatch(v.trim()) ? null : 'Format email tidak valid';
  }

  static String? password(String? v) => (v == null || v.length < 8) ? 'Password minimal 8 karakter' : null;

  static String? phone(String? v) {
    if (v == null || v.trim().isEmpty) return 'Nomor telepon wajib diisi';
    return RegExp(r'^\+?[0-9 \-]{8,16}$').hasMatch(v.trim()) ? null : 'Nomor telepon tidak valid';
  }

  static String? optionalPhone(String? v) => (v == null || v.trim().isEmpty) ? null : phone(v);

  static String? money(String? v) {
    if (v == null || v.trim().isEmpty) return 'Wajib diisi';
    final n = int.tryParse(v.replaceAll('.', '').trim());
    return (n == null || n < 0) ? 'Masukkan angka yang valid' : null;
  }

  static String? clinicCode(String? v) {
    if (v == null || v.trim().isEmpty) return 'Kode klinik wajib diisi';
    return RegExp(r'^[A-Za-z0-9]{6}$').hasMatch(v.trim()) ? null : 'Kode klinik 6 karakter';
  }

  static String? hm(String? v) => (v != null && RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').hasMatch(v)) ? null : 'Format JJ:MM';
}

int parseMoney(String v) => int.parse(v.replaceAll('.', '').trim());
