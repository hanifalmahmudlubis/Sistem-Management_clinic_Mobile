import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/csv.dart';
import 'package:klinikku/models/report.dart';

void main() {
  group('toCsv', () {
    test('contoh dari spesifikasi: kutip, koma, rumus, dan angka negatif', () {
      expect(toCsv([['dr. "A", Sp.A', '=1+1', -5]]), '"dr. ""A"", Sp.A",\'=1+1,-5\r\n');
    });

    test('setiap baris diakhiri CRLF dan baris kosong tetap ada', () {
      expect(toCsv([['a', 'b'], ['c']]), 'a,b\r\nc\r\n');
      expect(toCsv([]), '');
    });

    test('null menjadi kosong, angka tidak diubah', () {
      expect(toCsv([[null, 0, -1, 2.5, -0.5, BigInt.from(-9), 42]]), ',0,-1,2.5,-0.5,-9,42\r\n');
    });

    test('teks diawali = + - @ tab atau CR diberi awalan apostrof', () {
      expect(toCsv([['=1+1', '+1', '-1', '@SUM(A1)']]), "'=1+1,'+1,'-1,'@SUM(A1)\r\n");
      expect(toCsv([['-5']]), "'-5\r\n"); // teks '-5' bukan angka
      expect(toCsv([['\t=1']]), "'\t=1\r\n");
      expect(toCsv([['\r=1']]), '"\'\r=1"\r\n'); // CR memicu kutip juga
    });

    test('rumus yang berisi koma atau kutip tetap aman dan terkutip', () {
      expect(toCsv([['=HYPERLINK("http://x","y")']]), '"\'=HYPERLINK(""http://x"",""y"")"\r\n');
      expect(toCsv([['=A1,B1']]), '"\'=A1,B1"\r\n');
    });

    test('awalan hanya di awal sel; di tengah tidak diubah', () {
      expect(toCsv([['a=1', 'a-b', 'a@b', ' =1']]), 'a=1,a-b,a@b, =1\r\n');
    });

    test('baris baru di dalam sel dikutip', () {
      expect(toCsv([['baris1\nbaris2', 'a\r\nb']]), '"baris1\nbaris2","a\r\nb"\r\n');
    });

    test('unicode dan teks kosong apa adanya; kutip ganda digandakan', () {
      expect(toCsv([['Dokter Müller ☃ 医生', '', '"']]), 'Dokter Müller ☃ 医生,,""""\r\n');
    });

    test('tanda sama dengan lebar penuh bukan rumus dan tidak diubah', () {
      expect(toCsv([['＝1']]), '＝1\r\n');
    });
  });

  test('csvBytes diawali BOM UTF-8 lalu teks UTF-8', () {
    final b = csvBytes('é\r\n');
    expect(b.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
    expect(b.sublist(3), [0xC3, 0xA9, 13, 10]);
  });

  test('reportCsv: Belum selesai = total dikurangi selesai, dibatalkan, tidak hadir (angka menjumlah)', () {
    const rows = [
      ReportRow(doctorId: 'd1', doctorName: 'dr. A', total: 5, completed: 2, cancelled: 1, noShow: 0, paidTotal: 0),
    ];
    expect(rows.single.pending, 2);
    expect(reportCsv(rows).split('\r\n')[1], 'dr. A,5,2,1,0,2,0');
    expect(reportCsv(rows).split('\r\n')[2], 'Total,5,2,1,0,2,0');
  });

  test('reportCsv: judul, satu baris per dokter, baris total, nama berawalan rumus aman', () {
    const rows = [
      ReportRow(doctorId: 'd1', doctorName: '=cmd|x', total: 3, completed: 2, cancelled: 1, noShow: 0, paidTotal: 200000),
      ReportRow(doctorId: 'd2', doctorName: 'dr. B', total: 1, completed: 0, cancelled: 0, noShow: 1, paidTotal: 0),
    ];
    expect(
      reportCsv(rows).split('\r\n'),
      [
        'Dokter,Total janji,Selesai,Dibatalkan,Tidak hadir,Belum selesai,Pendapatan lunas (Rp)',
        "'=cmd|x,3,2,1,0,0,200000",
        'dr. B,1,0,0,1,0,0',
        'Total,4,2,1,1,0,200000',
        '',
      ],
    );
  });
}
