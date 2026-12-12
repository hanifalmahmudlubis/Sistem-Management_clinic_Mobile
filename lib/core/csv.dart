import 'dart:convert';
import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

/// Membagikan berkas CSV. Disuntik lewat Provider agar tes bisa memalsukannya.
///
/// Sengaja kelas tersendiri, bukan typedef fungsi: typedef hanyalah alias, jadi `Provider<CsvSharer>` akan sama dengan
/// `Provider<PdfSharer>` (tipe fungsinya identik) dan salah satunya menimpa yang lain.
class CsvSharer {
  final Future<void> Function(Uint8List bytes, String filename) share;
  const CsvSharer(this.share);
}

/// Di Android/iOS share_plus menulis berkas sementara bernama [filename] di folder cache aplikasi lalu membuka
/// lembar bagikan; di web ia mengunduh berkas bila lembar bagikan peramban tidak tersedia.
Future<void> _shareCsv(Uint8List bytes, String filename) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, mimeType: 'text/csv', name: filename)],
      fileNameOverrides: [filename],
      subject: filename,
      downloadFallbackEnabled: true,
    ),
  );
}

const defaultCsvSharer = CsvSharer(_shareCsv);

/// Isi berkas CSV dalam UTF-8 dengan BOM agar Excel membaca teks Indonesia (dan tanda baca khusus) dengan benar.
Uint8List csvBytes(String csv) => Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(csv)]);

const _formulaStarts = {'=', '+', '-', '@', '\t', '\r'};

/// CSV gaya RFC 4180: pemisah baris CRLF (setiap baris, termasuk yang terakhir, diakhiri CRLF), kolom yang berisi
/// koma, kutip, CR, atau LF diberi tanda kutip dan kutip digandakan; null menjadi kosong.
///
/// Pertahanan injeksi rumus: sel TEKS yang diawali `=`, `+`, `-`, `@`, tab, atau CR diberi awalan `'` agar
/// Excel/Sheets tidak menjalankannya. Angka bertipe num/BigInt tidak diubah (termasuk negatif). Teks `-5` (String)
/// tetap diberi awalan karena tidak ada cara membedakannya dari rumus. Karakter lebar penuh (mis. U+FF1D) tidak dikenali
/// spreadsheet sebagai rumus, jadi tidak diubah.
String toCsv(List<List<Object?>> rows) {
  final out = StringBuffer();
  for (final row in rows) {
    out.write(row.map(_cell).join(','));
    out.write('\r\n');
  }
  return out.toString();
}

String _cell(Object? v) {
  if (v == null) return '';
  var s = v.toString();
  if (v is! num && v is! BigInt && s.isNotEmpty && _formulaStarts.contains(s[0])) s = "'$s";
  if (s.contains(RegExp('[,"\r\n]'))) s = '"${s.replaceAll('"', '""')}"';
  return s;
}
