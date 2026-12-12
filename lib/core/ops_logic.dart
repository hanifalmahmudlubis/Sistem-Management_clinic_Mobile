// Logika murni operasional klinik (tanpa Flutter/Supabase) agar mudah dites. Lihat test/unit/clinic_ops_logic_test.dart.
import 'errors.dart';

/// Kode booking atau kode pasien yang diketik/dipindai: spasi dan tanda hubung dibuang, huruf besar.
/// Server melakukan hal yang sama; ini agar yang tampil dan yang dikirim jelas sama.
String normalizeCode(String raw) => raw.replaceAll(RegExp(r'[\s\-]'), '').toUpperCase();

String _digits(String s) => s.replaceAll(RegExp(r'[^0-9]'), '');

/// `tel:` dari angka saja (satu + di depan dipertahankan bila ada). Null bila bukan nomor yang masuk akal (8-15 angka).
/// Hanya angka yang disalin, jadi isian apa pun tidak bisa menyelipkan bagian lain ke alamat.
Uri? contactTelUri(String? phone) {
  if (phone == null) return null;
  final d = _digits(phone);
  if (d.length < 8 || d.length > 15) return null;
  return Uri(scheme: 'tel', path: phone.trim().startsWith('+') ? '+$d' : d);
}

/// `https://wa.me/<angka>`: nomor lokal berawalan 0 diubah ke kode negara 62. Null bila bukan nomor yang masuk akal.
Uri? whatsAppUri(String? phone) {
  if (phone == null) return null;
  var d = _digits(phone);
  if (d.startsWith('0')) d = '62${d.substring(1)}';
  if (d.length < 8 || d.length > 15) return null;
  return Uri(scheme: 'https', host: 'wa.me', path: d);
}

/// Hasil `add_walk_in`. Server mengembalikan NULL (bukan galat) untuk kode pasien yang salah, terpakai, atau
/// kedaluwarsa agar percobaan tercatat. NULL tidak boleh dianggap berhasil.
String walkInResult(Object? rpcResult, {required bool hadPatientCode}) {
  if (rpcResult is String && rpcResult.isNotEmpty) return rpcResult;
  if (rpcResult == null && hadPatientCode) throw businessError('patient_code_invalid');
  throw toAppException(StateError('hasil add_walk_in tidak dikenal'));
}

/// Tidak hadir baru boleh ditandai 30 menit setelah jam mulai (server tetap yang menentukan).
const noShowAfter = Duration(minutes: 30);
bool canMarkNoShow(DateTime startsAt, DateTime now) => !now.isBefore(startsAt.add(noShowAfter));

/// Rentang waktu UTC untuk satu hari kalender WIB ([day] = tanggal murni, UTC tengah malam).
({DateTime start, DateTime end}) wibDayBoundsUtc(DateTime day) {
  final start = DateTime.utc(day.year, day.month, day.day).subtract(const Duration(hours: 7));
  return (start: start, end: start.add(const Duration(days: 1)));
}

const maxInvoiceLines = 30;
const maxInvoicePrice = 100000000;
const maxInvoiceQty = 1000;

/// Satu baris rincian tagihan di formulir (teks bebas; harga rupiah bulat).
class DraftLine {
  final String name;
  final int price;
  final int qty;
  const DraftLine({required this.name, required this.price, required this.qty});
}

String _tidy(String v) => v.trim().replaceAll(RegExp(r'\s+'), ' ');

/// Pratinjau saja; total yang berlaku selalu dihitung server.
int draftTotal(List<DraftLine> lines) => lines.fold(0, (sum, l) => sum + l.price * l.qty);

/// Pemeriksaan yang sama dengan `create_invoice`. Mengembalikan pesan atau null bila valid.
String? validateDraft(List<DraftLine> lines) {
  if (lines.isEmpty) return 'Tambahkan minimal satu baris.';
  if (lines.length > maxInvoiceLines) return 'Maksimal $maxInvoiceLines baris.';
  for (final l in lines) {
    final n = _tidy(l.name);
    if (n.isEmpty || n.length > 100) return 'Nama baris harus 1 sampai 100 karakter.';
    if (l.price < 0 || l.price > maxInvoicePrice) return 'Harga harus 0 sampai 100.000.000.';
    if (l.qty < 1 || l.qty > maxInvoiceQty) return 'Jumlah harus 1 sampai 1000.';
  }
  return null;
}

/// Isi `p_items`: hanya name, price, qty. Tidak ada total dari klien.
List<Map<String, Object>> draftToJson(List<DraftLine> lines) => [
  for (final l in lines) {'name': _tidy(l.name), 'price': l.price, 'qty': l.qty},
];
