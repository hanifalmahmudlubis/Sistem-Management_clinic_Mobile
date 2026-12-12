import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/models/invoice.dart';

import '../fakes/browse_harness.dart';
import '../fakes/fake_patient_repository.dart';

Invoice fakeInvoice({String status = 'paid'}) => Invoice(
  id: 'i1',
  number: 'INV-20261214-001',
  status: status,
  method: status == 'paid' ? 'qris' : null,
  total: 125000,
  paidAt: status == 'paid' ? DateTime.utc(2026, 12, 14, 4) : null,
  voidReason: status == 'void' ? 'Salah input' : null,
  createdAt: DateTime.utc(2026, 12, 14, 3),
  items: const [
    InvoiceItem(name: 'Konsultasi', price: 75000, qty: 1),
    InvoiceItem(name: 'Obat', price: 25000, qty: 2),
  ],
);

void main() {
  testWidgets('riwayat: daftar rekam medis, ketuk membuka rincian lengkap untuk pasien', (tester) async {
    final repo = FakePatientRepository()..records = [fakeRecord()];
    await pump(tester, signedIn: true, initial: '/riwayat', patient: repo);
    expect(find.text('Klinik Sehat Medan'), findsOneWidget);
    expect(find.text('14 Desember 2026'), findsOneWidget);
    await tester.tap(find.text('Klinik Sehat Medan'));
    await tester.pumpAndSettle();
    // Pasien pemilik boleh melihat diagnosisnya sendiri di layar.
    expect(find.text('Faringitis akut berat'), findsOneWidget);
    expect(find.textContaining('Parasetamol 500 mg'), findsOneWidget);
    expect(find.text('Hasil lab normal'), findsOneWidget);
    expect(find.text('Kontrol bila demam lebih dari 3 hari'), findsOneWidget);
  });

  testWidgets('riwayat kosong', (tester) async {
    await pump(tester, signedIn: true, initial: '/riwayat');
    expect(find.text('Belum ada riwayat kunjungan'), findsOneWidget);
  });

  testWidgets('tamu di tab Riwayat melihat ajakan masuk', (tester) async {
    await pump(tester, initial: '/riwayat');
    expect(find.text('Masuk untuk melihat riwayat'), findsOneWidget);
  });

  testWidgets('unduh resep: PDF dibagikan dan tidak memuat diagnosis', (tester) async {
    final repo = FakePatientRepository()..records = [fakeRecord(assessment: 'DIAGNOSIS-RAHASIA')];
    final h = await pump(tester, signedIn: true, initial: '/riwayat/r1', patient: repo);
    await tester.scrollUntilVisible(find.byKey(const Key('pdf')), 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.byKey(const Key('pdf')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pdf')));
    await tester.pumpAndSettle();
    expect(h.shared.length, 1);
    expect(h.shared.single.filename, 'resep-2026-12-14.pdf');
    expect(latin1.decode(h.shared.single.bytes.sublist(0, 5)), '%PDF-');
    expect(latin1.decode(h.shared.single.bytes), isNot(contains('DIAGNOSIS-RAHASIA')));
  });

  testWidgets('tagihan: rincian, total, dan cara bayar', (tester) async {
    final repo = FakePatientRepository()..invoice = fakeInvoice();
    await pump(tester, signedIn: true, initial: '/tagihan/a1', patient: repo);
    expect(find.text('INV-20261214-001'), findsOneWidget);
    expect(find.text('Lunas'), findsOneWidget);
    expect(find.text('Rp 125.000'), findsOneWidget);
    expect(find.text('Obat x2'), findsOneWidget);
    expect(find.text('Rp 50.000'), findsOneWidget);
    expect(find.textContaining('QRIS'), findsOneWidget);
  });

  testWidgets('tagihan belum dibuat klinik: pesan jelas', (tester) async {
    await pump(tester, signedIn: true, initial: '/tagihan/a1');
    expect(find.text('Belum ada tagihan'), findsOneWidget);
  });

  testWidgets('tagihan dibatalkan menampilkan alasan', (tester) async {
    final repo = FakePatientRepository()..invoice = fakeInvoice(status: 'void');
    await pump(tester, signedIn: true, initial: '/tagihan/a1', patient: repo);
    expect(find.text('Dibatalkan'), findsOneWidget);
    expect(find.text('Alasan: Salah input'), findsOneWidget);
  });

  for (final w in [360.0, 1280.0]) {
    testWidgets('tanpa overflow: riwayat, rekam medis, tagihan lebar $w skala 2.0', (tester) async {
      final repo = FakePatientRepository()
        ..records = [fakeRecord()]
        ..invoice = fakeInvoice();
      await pump(tester, signedIn: true, initial: '/riwayat', patient: repo, size: Size(w, 900), textScale: 2.0);
      expect(tester.takeException(), isNull);
      await pump(tester, signedIn: true, initial: '/riwayat/r1', patient: repo, size: Size(w, 900), textScale: 2.0);
      for (final k in ['assessment', 'pdf', 'invoice']) {
        await tester.scrollUntilVisible(find.byKey(Key(k)), 200, scrollable: find.byType(Scrollable).first);
      }
      expect(tester.takeException(), isNull);
      await pump(tester, signedIn: true, initial: '/tagihan/a1', patient: repo, size: Size(w, 900), textScale: 2.0);
      await tester.scrollUntilVisible(find.byKey(const Key('invoice-total')), 200, scrollable: find.byType(Scrollable).first);
      expect(tester.takeException(), isNull);
    });
  }
}
