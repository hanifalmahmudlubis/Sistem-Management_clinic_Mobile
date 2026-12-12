import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/csv.dart';
import 'package:klinikku/data/clinic_repository.dart';
import 'package:klinikku/models/account.dart';
import 'package:klinikku/models/partner.dart';
import 'package:klinikku/models/report.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../fakes/browse_harness.dart';
import '../fakes/fake_auth_repository.dart';
import '../fakes/fake_clinic_repository.dart';

final _clinicAuth = fakeSnapshot(methods: const {'password', 'totp'}, aal2: true, totpFactorId: 'f1', role: Role.clinic, consent: false);

const _rows = [
  ReportRow(doctorId: 'd1', doctorName: 'dr. Andalas', total: 3, completed: 1, cancelled: 1, noShow: 1, paidTotal: 1250000),
  ReportRow(doctorId: 'd2', doctorName: 'dr. Andara', total: 3, completed: 2, cancelled: 0, noShow: 0, paidTotal: 20000),
];

class _Shared {
  final files = <({Uint8List bytes, String name})>[];
  Object? failWith;
}

Future<void> _open(
  WidgetTester tester,
  FakeClinicRepository repo,
  _Shared shared, {
  Size size = const Size(400, 900),
  double textScale = 1.0,
}) async {
  await pump(
    tester,
    initial: '/mitra/laporan',
    size: size,
    textScale: textScale,
    snapshot: _clinicAuth,
    extra: <SingleChildWidget>[
      Provider<ClinicRepository>.value(value: repo),
      Provider<CsvSharer>.value(
        value: CsvSharer((bytes, name) async {
          if (shared.failWith != null) throw shared.failWith!;
          shared.files.add((bytes: bytes, name: name));
        }),
      ),
    ],
  );
}

Future<void> _tap(WidgetTester t, String key) async {
  final f = find.byKey(Key(key));
  await t.scrollUntilVisible(f, 300, scrollable: find.byType(Scrollable).first);
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  FakeClinicRepository repo() => FakeClinicRepository(clinic: approvedClinic)..reportRows = _rows;

  testWidgets('memuat 7 hari WIB: total, per dokter, rupiah', (tester) async {
    final r = repo();
    await _open(tester, r, _Shared());
    expect(r.calls.where((c) => c.startsWith('report')), ['report:2026-12-05:2026-12-11']);
    expect(find.text('5 Desember 2026 sampai 11 Desember 2026'), findsOneWidget);
    expect(find.text('Pendapatan lunas: Rp 1.270.000'), findsOneWidget); // total
    expect(find.text('Pendapatan lunas: Rp 1.250.000'), findsOneWidget);
    expect(find.text('dr. Andalas'), findsOneWidget);
    expect(find.text('Pendapatan lunas: Rp 20.000'), findsOneWidget);
    expect(find.text('Janji: 6'), findsOneWidget);
    // d1: 3 = 1 + 1 + 1 + 0; d2: 3 = 2 + 0 + 0 + 1; total 1 belum selesai.
    expect(find.text('Belum selesai: 1'), findsNWidgets(2)); // total dan dr. Andara
    expect(find.text('Belum selesai: 0'), findsOneWidget); // dr. Andalas
  });

  testWidgets('rentang cepat memanggil rentang yang tepat', (tester) async {
    final r = repo();
    await _open(tester, r, _Shared());
    await _tap(tester, 'report-preset-today');
    await _tap(tester, 'report-preset-thisMonth');
    await _tap(tester, 'report-preset-lastMonth');
    expect(r.calls.where((c) => c.startsWith('report')), [
      'report:2026-12-05:2026-12-11',
      'report:2026-12-11:2026-12-11',
      'report:2026-12-01:2026-12-11',
      'report:2026-11-01:2026-11-30',
    ]);
    expect(find.text('1 November 2026 sampai 30 November 2026'), findsOneWidget);
  });

  testWidgets('rentang sendiri lewat pemilih tanggal', (tester) async {
    final r = repo();
    await _open(tester, r, _Shared());
    await _tap(tester, 'report-pick');
    expect(find.text('Pilih rentang tanggal'), findsOneWidget);
    await tester.tap(find.text('Pakai'));
    await tester.pumpAndSettle();
    expect(r.calls.where((c) => c.startsWith('report')).last, 'report:2026-12-05:2026-12-11'); // pilihan awal tidak menggeser hari
  });

  testWidgets('ekspor CSV: nama berkas, BOM, isi, dan tanpa data pasien', (tester) async {
    final shared = _Shared();
    await _open(tester, repo(), shared);
    await _tap(tester, 'report-export');
    expect(shared.files, hasLength(1));
    final f = shared.files.single;
    expect(f.name, 'laporan_2026-12-05_2026-12-11.csv');
    expect(f.bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
    final text = String.fromCharCodes(f.bytes.sublist(3));
    expect(text, contains('dr. Andalas,3,1,1,1,0,1250000\r\n'));
    expect(text, contains('Total,6,3,1,1,1,1270000\r\n'));
  });

  testWidgets('ekspor gagal tampil sopan dan bisa diulang', (tester) async {
    final shared = _Shared()..failWith = StateError('rahasia');
    await _open(tester, repo(), shared);
    await _tap(tester, 'report-export');
    expect(find.text('Berkas tidak bisa dibagikan. Coba lagi.'), findsOneWidget);
    expect(find.textContaining('rahasia'), findsNothing);
    shared.failWith = null;
    await tester.pump(const Duration(seconds: 5));
    await _tap(tester, 'report-export');
    expect(shared.files, hasLength(1));
  });

  testWidgets('tanpa aktivitas: pesan kosong, angka nol, tetap ada dokter', (tester) async {
    final r = FakeClinicRepository(clinic: approvedClinic)
      ..reportRows = const [ReportRow(doctorId: 'd1', doctorName: 'dr. Andalas', total: 0, completed: 0, cancelled: 0, noShow: 0, paidTotal: 0)];
    await _open(tester, r, _Shared());
    expect(find.byKey(const Key('report-empty')), findsOneWidget);
    expect(find.text('dr. Andalas'), findsOneWidget);
    expect(find.text('Pendapatan lunas: Rp 0'), findsWidgets);
  });

  testWidgets('klinik tanpa dokter: keadaan kosong', (tester) async {
    await _open(tester, FakeClinicRepository(clinic: approvedClinic), _Shared());
    expect(find.text('Belum ada dokter'), findsOneWidget);
    expect(find.byKey(const Key('report-export')), findsNothing);
  });

  testWidgets('galat server tampil pesan Indonesia dan Coba lagi memuat ulang', (tester) async {
    final r = repo()..failWith = StateError('rahasia internal');
    await _open(tester, r, _Shared());
    expect(find.text('Terjadi kesalahan. Coba lagi.'), findsOneWidget);
    expect(find.textContaining('rahasia'), findsNothing);
    r.failWith = null;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(find.text('dr. Andalas'), findsOneWidget);
  });

  testWidgets('klinik beku tetap melihat laporan riwayat', (tester) async {
    final suspended = FakeClinicRepository(clinic: const OwnClinic(id: 'c1', status: ClinicStatus.suspended, name: 'Klinik Beku', statusReason: 'Izin habis'))..reportRows = _rows;
    await _open(tester, suspended, _Shared());
    expect(find.text('dr. Andalas'), findsOneWidget);
  });

  testWidgets('tidak ada luapan pada 360 px dengan teks 2.0, tombol utama terjangkau', (tester) async {
    final shared = _Shared();
    await _open(tester, repo(), shared, size: const Size(360, 780), textScale: 2.0);
    expect(tester.takeException(), isNull);
    final export = find.byKey(const Key('report-export'));
    await tester.scrollUntilVisible(export, 300, scrollable: find.byType(Scrollable).first);
    expect(tester.getSize(export).height, greaterThanOrEqualTo(48));
    for (final k in ['report-pick']) {
      await tester.scrollUntilVisible(find.byKey(Key(k)), -300, scrollable: find.byType(Scrollable).first);
      expect(tester.getSize(find.byKey(Key(k))).height, greaterThanOrEqualTo(48));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('dari tab Lainnya ada tautan Laporan klinik', (tester) async {
    await pump(
      tester,
      initial: '/mitra/lainnya',
      snapshot: _clinicAuth,
      extra: [Provider<ClinicRepository>.value(value: repo()), Provider<CsvSharer>.value(value: CsvSharer((b, n) async {}))],
    );
    await _tap(tester, 'more_report');
    expect(find.text('Laporan klinik'), findsWidgets);
    expect(find.byKey(const Key('report-export')), findsOneWidget);
  });
}
