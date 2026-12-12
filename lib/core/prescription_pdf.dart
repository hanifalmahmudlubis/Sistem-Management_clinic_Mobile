import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/record.dart';
import 'wib.dart';

/// Membagikan atau mencetak berkas PDF. Disuntik lewat Provider agar tes bisa memalsukannya.
typedef PdfSharer = Future<void> Function(Uint8List bytes, String filename);

Future<void> defaultPdfSharer(Uint8List bytes, String filename) => Printing.sharePdf(bytes: bytes, filename: filename);

/// Baris-baris isi resep. Diagnosis dan catatan klinis lain SENGAJA tidak ikut:
/// resep dibawa ke apotek dan hanya memuat yang perlu apotek.
List<String> prescriptionLines(MedicalRecord r) => [
  'Resep',
  'Pasien: ${r.patientName}',
  'Dokter: ${r.doctorName}',
  'Klinik: ${r.clinicName}',
  'Tanggal: ${formatWibDate(r.createdAt)}',
  for (var i = 0; i < r.prescriptions.length; i++)
    '${i + 1}. ${_line(r.prescriptions[i])}',
];

String _line(PrescriptionLine p) =>
    [p.name, if (p.dose.isNotEmpty) p.dose, if (p.instructions.isNotEmpty) p.instructions].join(' - ');

/// Dokumen resep. [compress] false hanya untuk tes (agar teks bisa diperiksa langsung).
pw.Document buildPrescriptionDocument(MedicalRecord r, {bool compress = true}) {
  final lines = prescriptionLines(r);
  final doc = pw.Document(compress: compress, title: 'Resep', author: r.clinicName);
  doc.addPage(
    pw.MultiPage(
      build: (context) => [
        pw.Text(lines.first, style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 12),
        for (final l in lines.skip(1).take(4)) pw.Text(l, style: const pw.TextStyle(fontSize: 12)),
        pw.SizedBox(height: 16),
        for (final l in lines.skip(5)) pw.Padding(padding: const pw.EdgeInsets.only(bottom: 6), child: pw.Text(l)),
      ],
    ),
  );
  return doc;
}

Future<Uint8List> buildPrescriptionPdf(MedicalRecord r) => buildPrescriptionDocument(r).save();
