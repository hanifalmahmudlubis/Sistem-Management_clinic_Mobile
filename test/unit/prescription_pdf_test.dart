import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/prescription_pdf.dart';

import '../fakes/fake_patient_repository.dart';

/// Mengambil teks dari aliran isi PDF tanpa kompresi: tiap kata ditulis sebagai `[(kata)]TJ`.
String pdfText(List<int> bytes) =>
    RegExp(r'\[\((.*?)\)\]TJ').allMatches(latin1.decode(bytes)).map((m) => m.group(1)).join(' ');

void main() {
  test('baris resep memuat pasien, dokter, klinik, tanggal WIB, dan setiap obat tanpa diagnosis', () {
    final lines = prescriptionLines(fakeRecord());
    final text = lines.join('\n');
    expect(text, contains('Budi Santoso'));
    expect(text, contains('dr. Ani Lubis'));
    expect(text, contains('Klinik Sehat Medan'));
    expect(text, contains('14 Desember 2026'));
    expect(text, contains('Parasetamol 500 mg'));
    expect(text, contains('Amoksisilin 500 mg - 3 x 1 - Habiskan'));
    for (final secret in ['Faringitis', 'Nyeri menelan', 'Tonsil', 'Istirahat', 'Kontrol bila']) {
      expect(text, isNot(contains(secret)));
    }
  });

  test('PDF hasil: berkas PDF sah; teksnya memuat resep dan tidak memuat diagnosis', () async {
    final r = fakeRecord(assessment: 'DIAGNOSIS-RAHASIA-XYZ');
    final bytes = await buildPrescriptionPdf(r);
    expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
    // Tanpa kompresi, teks bisa diekstrak dari aliran isi halaman.
    final raw = pdfText(await buildPrescriptionDocument(r, compress: false).save());
    expect(raw, contains('Parasetamol 500 mg'));
    expect(raw, contains('dr. Ani Lubis'));
    expect(raw, contains('Budi Santoso'));
    expect(raw, contains('Klinik Sehat Medan'));
    expect(raw, contains('14 Desember 2026'));
    expect(raw, isNot(contains('DIAGNOSIS-RAHASIA-XYZ')));
    expect(raw, isNot(contains('Faringitis')));
    expect(raw, isNot(contains('Tonsil')));
  });
}
