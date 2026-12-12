import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../fakes/browse_harness.dart';
import '../fakes/fake_catalog_repository.dart';

String loc(GoRouter r) => r.routeInformationProvider.value.uri.toString();
void main() {
  testWidgets('tamu melihat daftar klinik di beranda tanpa login', (
    tester,
  ) async {
    final h = await pump(tester);
    expect(loc(h.router), '/');
    expect(find.text('Klinik Sehat Medan'), findsOneWidget);
    expect(find.text('Buka hari ini'), findsWidgets);
  });

  testWidgets('tab Janji, Riwayat, Akun untuk tamu berisi ajakan masuk', (
    tester,
  ) async {
    final h = await pump(tester);
    await tester.tap(navLabel('Janji'));
    await tester.pumpAndSettle();
    expect(loc(h.router), '/janji');
    expect(find.text('Masuk untuk membuat janji'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
    await tester.pumpAndSettle();
    expect(loc(h.router), '/masuk?next=%2Fjanji');

    final h2 = await pump(tester, initial: '/riwayat');
    expect(find.text('Masuk untuk melihat riwayat'), findsOneWidget);
    expect(loc(h2.router), '/riwayat');
    await pump(tester, initial: '/akun');
    expect(find.text('Masuk ke KlinikKu'), findsOneWidget);
  });

  testWidgets(
    'klinik direktori: Belum bergabung, tanpa Buat janji, ada ajakan klaim dan atribusi OSM',
    (tester) async {
      await pump(tester, initial: '/direktori/d1');
      expect(find.text('Klinik Harapan'), findsOneWidget);
      expect(find.text('Belum bergabung'), findsOneWidget);
      expect(find.text('Buat janji'), findsNothing);
      expect(find.text('© kontributor OpenStreetMap'), findsOneWidget);
      await tester.ensureVisible(find.text('Ini klinik saya? Daftarkan'));
      await tester.tap(find.text('Ini klinik saya? Daftarkan'));
      await tester.pumpAndSettle();
      expect(find.text('Daftarkan klinik'), findsWidgets); // judul layar daftar mitra (bilah atas kini tanpa judul)
    },
  );

  testWidgets(
    'pencarian: segmen Belum bergabung menampilkan direktori dengan atribusi',
    (tester) async {
      await pump(tester, initial: '/cari');
      expect(find.text('© kontributor OpenStreetMap'), findsNothing);
      await tester.tap(find.text('Belum bergabung'));
      await tester.pumpAndSettle();
      expect(find.text('Klinik Harapan'), findsOneWidget);
      expect(find.text('© kontributor OpenStreetMap'), findsOneWidget);
    },
  );

  testWidgets('gagal memuat menampilkan Coba lagi dan pulih', (tester) async {
    final catalog = FakeCatalogRepository()..failNext = 1;
    await pump(tester, catalog: catalog);
    expect(find.text('Coba lagi'), findsOneWidget);
    expect(find.text('Klinik Sehat Medan'), findsNothing);
    await tester.ensureVisible(find.text('Coba lagi'));
    await tester.pump();
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    // Beranda kini lebih panjang (tile + banner): gulir ke kartu klinik.
    await tester.scrollUntilVisible(find.text('Klinik Sehat Medan'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Klinik Sehat Medan'), findsOneWidget);
  });

  testWidgets('daftar kosong menampilkan keadaan kosong', (tester) async {
    final catalog = FakeCatalogRepository()..clinics = [];
    await pump(tester, catalog: catalog, initial: '/cari');
    expect(find.text('Klinik tidak ditemukan'), findsOneWidget);
  });

  testWidgets('pencarian ditunda 350 ms dan hasil usang diabaikan', (
    tester,
  ) async {
    final catalog = FakeCatalogRepository();
    await pump(tester, catalog: catalog, initial: '/cari');
    final before = catalog.searches.length;
    final slow = Completer<void>();
    catalog.gate = (f) => f.query == 'a' ? slow.future : Future.value();

    await tester.enterText(find.byType(TextField).first, 'a');
    await tester.pump(const Duration(milliseconds: 300));
    expect(catalog.searches.length, before, reason: 'belum lewat 350 ms');
    await tester.pump(const Duration(milliseconds: 60));
    expect(catalog.searches.last.query, 'a');

    catalog.clinics = [fakeClinic];
    await tester.enterText(find.byType(TextField).first, 'ab');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(catalog.searches.last.query, 'ab');
    expect(find.text('Klinik Sehat Medan'), findsOneWidget);

    // Jawaban "a" yang terlambat tidak boleh menimpa hasil "ab".
    catalog.clinics = [];
    slow.complete();
    await tester.pumpAndSettle();
    expect(find.text('Klinik Sehat Medan'), findsOneWidget);
  });

  testWidgets(
    'halaman klinik: dokter tampil, Buat janji untuk tamu membuka pemilihan jam, telepon memakai tel:',
    (tester) async {
      final h = await pump(tester, initial: '/klinik/c1');
      expect(find.text('Klinik Sehat Medan'), findsWidgets);
      expect(find.text('dr. Ani Lubis'), findsOneWidget);
      await tester.tap(find.text('Telepon'));
      await tester.pump();
      expect(h.opened.single.scheme, 'tel');
      await tester.ensureVisible(find.text('Buat janji'));
      await tester.pump();
      await tester.tap(find.text('Buat janji'));
      await tester.pumpAndSettle();
      expect(loc(h.router), '/janji/pilih?dokter=dr1'); // tamu boleh memilih jam; masuk baru saat membuat janji
    },
  );

  testWidgets('dropdown spesialis menampilkan filter dari URL walau daftar spesialis terlambat', (tester) async {
    final gate = Completer<void>();
    final catalog = FakeCatalogRepository()..specialtiesGate = gate.future;
    await pump(tester, initial: '/cari?spesialis=1', catalog: catalog);
    gate.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<DropdownButton<int?>>(find.byType(DropdownButton<int?>)).value, 1);
    expect(find.widgetWithText(DropdownButtonFormField<int?>, 'Umum'), findsOneWidget);
    expect(catalog.searches.first.specialtyId, 1);
  });

  testWidgets('telepon gagal dibuka (false) menampilkan pesan Indonesia', (tester) async {
    await pump(tester, initial: '/klinik/c1', opener: (_) async => false);
    await tester.tap(find.text('Telepon'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Tidak bisa membuka telepon di perangkat ini.'), findsOneWidget);
  });

  testWidgets('peta melempar galat: pesan aman tanpa teks mentah', (tester) async {
    await pump(tester, initial: '/klinik/c1', opener: (_) async => throw Exception('RAW-DETAIL'));
    await tester.tap(find.text('Lihat peta'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Tidak bisa membuka peta.'), findsOneWidget);
    expect(find.textContaining('RAW-DETAIL'), findsNothing);
  });

  testWidgets('Buat janji untuk user masuk membuka pemilihan jam', (
    tester,
  ) async {
    final h = await pump(tester, initial: '/klinik/c1', signedIn: true);
    await tester.ensureVisible(find.text('Buat janji'));
    await tester.pump();
    await tester.tap(find.text('Buat janji'));
    await tester.pumpAndSettle();
    expect(loc(h.router), '/janji/pilih?dokter=dr1');
    expect(find.text('Konfirmasi janji'), findsWidgets);
  });

  for (final route in ['/', '/cari', '/klinik/c1', '/direktori/d1', '/akun']) {
    for (final w in [360.0, 1280.0]) {
      for (final dark in [false, true]) {
        testWidgets(
          'tanpa overflow: $route lebar $w skala 2.0 ${dark ? 'gelap' : 'terang'}',
          (tester) async {
            await pump(
              tester,
              initial: route,
              size: Size(w, 800),
              textScale: 2.0,
              brightness: dark ? Brightness.dark : Brightness.light,
            );
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }
}
