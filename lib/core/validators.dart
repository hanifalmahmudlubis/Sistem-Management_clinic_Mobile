// Validator form. Mengembalikan pesan error (bahasa Indonesia) atau null.
class V {
  static String? required(String? v, [String label = 'Kolom ini']) => (v == null || v.trim().isEmpty) ? '$label wajib diisi' : null;

  static String? email(String? v) {
    if (v == null || v.trim().isEmpty) return 'Email wajib diisi';
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$').hasMatch(v.trim()) ? null : 'Format email tidak valid';
  }

  /// Password akun mitra: minimal 12 karakter (sama dengan aturan server).
  static String? password(String? v) => (v == null || v.length < 12) ? 'Password minimal 12 karakter' : null;

  static String? name(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return 'Nama wajib diisi';
    return (t.length < 2 || t.length > 100) ? 'Nama harus 2 sampai 100 karakter' : null;
  }

  static String? phone(String? v) {
    if (v == null || v.trim().isEmpty) return 'Nomor telepon wajib diisi';
    return RegExp(r'^\+?[0-9 \-]{8,16}$').hasMatch(v.trim()) ? null : 'Nomor telepon tidak valid';
  }

  /// Teks wajib dengan panjang tertentu (setelah spasi dirapikan).
  static String? length(String? v, String label, int min, int max) {
    final t = (v ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
    if (t.isEmpty) return '$label wajib diisi';
    return (t.length < min || t.length > max) ? '$label harus $min sampai $max karakter' : null;
  }

  /// NIB: 13 angka (spasi diabaikan).
  static String? nib(String? v) {
    if (v == null || v.trim().isEmpty) return 'NIB wajib diisi';
    return RegExp(r'^[0-9]{13}$').hasMatch(normalizeNib(v)) ? null : 'NIB harus 13 angka';
  }

  /// Telepon kantor klinik: 6–15 angka, boleh diawali +.
  static String? officePhone(String? v) {
    if (v == null || v.trim().isEmpty) return 'Nomor telepon wajib diisi';
    return RegExp(r'^\+?[0-9]{6,15}$').hasMatch(normalizePhone(v)) ? null : 'Nomor telepon tidak valid';
  }

  /// Tanggal `HH-BB-TTTT`.
  static String? date(String? v) {
    if (v == null || v.trim().isEmpty) return 'Tanggal wajib diisi';
    return parseDate(v) == null ? 'Format tanggal HH-BB-TTTT' : null;
  }

  /// Rupiah tanpa desimal, titik ribuan boleh (mis. `150.000`).
  static String? money(String? v) {
    if (v == null || v.trim().isEmpty) return 'Tarif wajib diisi';
    final n = parseMoney(v);
    return (n == null || n > 100000000) ? 'Tarif tidak valid' : null;
  }

  /// Jam `HH:MM` (boleh `HH.MM`).
  static String? time(String? v) => parseTime(v) == null ? 'Format jam HH:MM' : null;

  /// Kode 6 angka (kode email atau authenticator).
  static String? code(String? v) {
    if (v == null || v.trim().isEmpty) return 'Kode wajib diisi';
    return RegExp(r'^[0-9]{6}$').hasMatch(v.trim()) ? null : 'Kode terdiri dari 6 angka';
  }
}

/// NIB tanpa spasi (sama dengan perapian di database).
String normalizeNib(String v) => v.replaceAll(RegExp(r'\s'), '');

/// `061-123 4567` -> `0611234567` (sama dengan perapian di database).
String normalizePhone(String v) => v.trim().replaceAll(RegExp(r'[\s\-().]'), '');

/// `31-12-2027` (atau `31/12/2027`) -> tanggal UTC; null bila tidak sah.
DateTime? parseDate(String? v) {
  final m = RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})$').firstMatch((v ?? '').trim());
  if (m == null) return null;
  final d = int.parse(m[1]!), mo = int.parse(m[2]!), y = int.parse(m[3]!);
  final date = DateTime.utc(y, mo, d);
  return (date.year == y && date.month == mo && date.day == d) ? date : null;
}

/// Tanggal -> `31-12-2027` untuk kolom isian.
String formatDateField(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';

/// `150.000` / `Rp 150000` -> 150000; null bila tidak sah.
int? parseMoney(String? v) {
  final t = (v ?? '').trim().replaceFirst(RegExp(r'^Rp\.?\s*', caseSensitive: false), '');
  if (!RegExp(r'^[0-9][0-9.]*$').hasMatch(t)) return null;
  return int.tryParse(t.replaceAll('.', ''));
}

/// `8:00` / `08.00` -> `08:00`; null bila tidak sah.
String? parseTime(String? v) {
  final m = RegExp(r'^(\d{1,2})[:.](\d{2})$').firstMatch((v ?? '').trim());
  if (m == null) return null;
  final h = int.parse(m[1]!), mi = int.parse(m[2]!);
  if (h > 23 || mi > 59) return null;
  return '${h.toString().padLeft(2, '0')}:${mi.toString().padLeft(2, '0')}';
}
