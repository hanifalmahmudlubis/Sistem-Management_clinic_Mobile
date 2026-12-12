import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/features/browse/home_screen.dart' show SpecialtyTile;
import 'package:klinikku/models/clinic.dart';

import '../fakes/browse_harness.dart';
import '../fakes/fake_catalog_repository.dart';

List<ClinicSummary> manyClinics(int n) => [
  for (var i = 0; i < n; i++)
    ClinicSummary(
      id: 'c$i',
      name: 'Klinik Nomor $i',
      kind: 'pratama',
      address: 'Jl. Contoh $i',
      district: 'Medan Johor',
    ),
];

double height(WidgetTester tester, Finder f) => tester.getSize(f.first).height;

Finder ancestorButton(String label) => find
    .ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    )
    .first;

void main() {
  group('pencarian', () {
    testWidgets(
      'hasil lama tetap tampil (dengan indikator tipis) selama query baru ditahan',
      (tester) async {
        final catalog = FakeCatalogRepository();
        await pump(tester, catalog: catalog, initial: '/cari');
        expect(find.text('Klinik Sehat Medan'), findsOneWidget);

        final hold = Completer<void>();
        catalog.gate = (f) => f.query == 'x' ? hold.future : Future.value();
        await tester.enterText(find.byType(TextField).first, 'x');
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text('Klinik Sehat Medan'), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);

        catalog.clinics = [];
        hold.complete();
        await tester.pumpAndSettle();
        expect(find.byType(LinearProgressIndicator), findsNothing);
        expect(find.text('Klinik Sehat Medan'), findsNothing);
        expect(find.text('Klinik tidak ditemukan'), findsOneWidget);
      },
    );

    testWidgets(
      'paging memakai filter dari daftar yang tampil, bukan yang menunggu debounce',
      (tester) async {
        final catalog = FakeCatalogRepository()..clinics = manyClinics(20);
        await pump(tester, catalog: catalog, initial: '/cari');

        await tester.enterText(find.byType(TextField).first, 'ab');
        await tester.pump(
          const Duration(milliseconds: 100),
        ); // belum lewat 350 ms
        await tester.ensureVisible(find.text('Muat lebih banyak'));
        await tester.pump();
        await tester.tap(find.text('Muat lebih banyak'));
        await tester.pump();

        expect(
          catalog.searches.last.query,
          '',
          reason: 'bukan "ab" yang belum dijalankan',
        );
        expect(catalog.searchOffsets.last, 20);

        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        expect(catalog.searches.last.query, 'ab');
      },
    );
  });

  group('direktori', () {
    testWidgets('Muat lebih banyak memuat halaman berikutnya', (tester) async {
      final catalog = FakeCatalogRepository()
        ..directoryEntries = [
          for (var i = 0; i < 60; i++)
            DirectoryClinic(
              id: 'd$i',
              name: 'Klinik Direktori $i',
              lat: 3.5,
              lng: 98.6,
            ),
        ];
      await pump(tester, catalog: catalog, initial: '/cari');
      await tester.tap(find.text('Belum bergabung'));
      await tester.pumpAndSettle();

      expect(find.text('Klinik Direktori 49'), findsOneWidget);
      expect(find.text('Klinik Direktori 50'), findsNothing);
      await tester.ensureVisible(find.text('Muat lebih banyak'));
      await tester.pump();
      await tester.tap(find.text('Muat lebih banyak'));
      await tester.pumpAndSettle();

      expect(catalog.directoryCalls.last.offset, 50);
      expect(find.text('Klinik Direktori 59'), findsOneWidget);
      expect(
        find.text('Muat lebih banyak'),
        findsNothing,
        reason: 'halaman terakhir pendek',
      );
      await tester.scrollUntilVisible(find.text('© kontributor OpenStreetMap'), 500);
      expect(find.text('© kontributor OpenStreetMap'), findsOneWidget);
    });

    test('lat/lng null tetap null, tidak menjadi 0', () {
      final c = DirectoryClinic.fromRow({
        'id': 'd',
        'name': 'X',
        'lat': null,
        'lng': null,
        'district': null,
      });
      expect(c.lat, isNull);
      expect(c.lng, isNull);
      final withPoint = DirectoryClinic.fromRow({
        'id': 'd',
        'name': 'X',
        'lat': 3,
        'lng': 98.5,
      });
      expect(withPoint.lat, 3.0);
    });

    testWidgets('tanpa koordinat tidak ada tombol peta; dengan koordinat ada', (
      tester,
    ) async {
      final catalog = FakeCatalogRepository()
        ..directoryDetail = const DirectoryClinic(
          id: 'd2',
          name: 'Tanpa Titik',
        );
      await pump(tester, catalog: catalog, initial: '/direktori/d2');
      expect(find.text('Tanpa Titik'), findsOneWidget);
      expect(find.text('Lihat peta'), findsNothing);

      await pump(tester, initial: '/direktori/d1');
      expect(find.text('Lihat peta'), findsOneWidget);
    });
  });

  group('halaman klinik', () {
    testWidgets('label hari tidak terpotong pada skala teks 2.0 lebar 360', (
      tester,
    ) async {
      await pump(
        tester,
        initial: '/klinik/c1',
        size: const Size(360, 900),
        textScale: 2.0,
      );
      for (final day in ['Senin', 'Selasa', 'Kamis', 'Minggu']) {
        await tester.scrollUntilVisible(find.text(day), 200);
        final p = tester.renderObject<RenderParagraph>(find.text(day));
        expect(
          p.size.width + 0.5,
          greaterThanOrEqualTo(p.getMaxIntrinsicWidth(double.infinity)),
          reason: '$day terpotong',
        );
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('tanpa dokter: keadaan kosong', (tester) async {
      final catalog = FakeCatalogRepository()..doctors = [];
      await pump(tester, catalog: catalog, initial: '/klinik/c1');
      expect(find.text('Belum ada dokter yang tampil.'), findsOneWidget);
      expect(find.text('Buat janji'), findsNothing);
    });

    testWidgets('gagal memuat: Coba lagi memulihkan', (tester) async {
      final catalog = FakeCatalogRepository()..failNext = 1;
      await pump(tester, catalog: catalog, initial: '/klinik/c1');
      expect(find.text('Coba lagi'), findsOneWidget);
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Coba lagi'), findsNothing);
      expect(find.text('Klinik Sehat Medan'), findsWidgets);
    });

    testWidgets('klinik tidak ditemukan: pesan jelas dan Coba lagi', (
      tester,
    ) async {
      final catalog = FakeCatalogRepository()..notFound = true;
      await pump(tester, catalog: catalog, initial: '/klinik/c1');
      expect(find.text('Klinik tidak ditemukan.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });
  });

  group('halaman direktori', () {
    testWidgets('gagal memuat: Coba lagi memulihkan', (tester) async {
      final catalog = FakeCatalogRepository()..failNext = 1;
      await pump(tester, catalog: catalog, initial: '/direktori/d1');
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(find.text('Belum bergabung'), findsNothing);
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Klinik Harapan'), findsOneWidget);
      expect(find.text('Belum bergabung'), findsOneWidget);
    });

    testWidgets(
      'entri tidak ada (sudah diklaim): pesan jelas dan tanpa tombol janji',
      (tester) async {
        final catalog = FakeCatalogRepository()..notFound = true;
        await pump(tester, catalog: catalog, initial: '/direktori/d1');
        expect(find.text('Klinik tidak ditemukan.'), findsOneWidget);
        expect(find.text('Buat janji'), findsNothing);
      },
    );
  });

  group('aksesibilitas', () {
    testWidgets('target sentuh aksi utama minimal 48dp', (tester) async {
      await pump(tester, initial: '/klinik/c1');
      for (final label in ['Telepon', 'Lihat peta']) {
        expect(
          height(tester, ancestorButton(label)),
          greaterThanOrEqualTo(48),
          reason: label,
        );
      }
      await tester.ensureVisible(find.text('Buat janji'));
      expect(
        height(tester, ancestorButton('Buat janji')),
        greaterThanOrEqualTo(48),
      );

      await pump(tester, initial: '/direktori/d1');
      expect(
        height(tester, ancestorButton('Ini klinik saya? Daftarkan')),
        greaterThanOrEqualTo(48),
      );
    });

    testWidgets('filter, segmen, dan kolom pilihan di pencarian minimal 48dp', (
      tester,
    ) async {
      await pump(tester, initial: '/cari');
      for (final t in [
        find.byType(FilterChip).first,
        find.byType(FilterChip).last,
        find.byType(SegmentedButton<bool>),
        find.byType(DropdownButtonFormField<String?>),
        find.byType(DropdownButtonFormField<int?>),
        find.byType(TextField).first,
      ]) {
        expect(height(tester, t), greaterThanOrEqualTo(48), reason: '$t');
      }
    });

    testWidgets('tile spesialis di beranda minimal 48dp', (tester) async {
      await pump(tester);
      expect(height(tester, find.byType(SpecialtyTile).first), greaterThanOrEqualTo(48));
    });

    testWidgets('aksi punya label semantik dan berperan tombol', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester, initial: '/klinik/c1');
      for (final label in ['Telepon', 'Lihat peta']) {
        expect(
          tester.getSemantics(ancestorButton(label)),
          containsSemantics(label: label, isButton: true, isEnabled: true),
        );
      }
      await pump(tester);
      expect(
        tester.getSemantics(
          find.bySemanticsLabel('Cari klinik, dokter, atau spesialis'),
        ),
        containsSemantics(
          label: 'Cari klinik, dokter, atau spesialis',
          isButton: true,
        ),
      );
      handle.dispose();
    });
  });
}
