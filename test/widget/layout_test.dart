import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/nav.dart';
import 'package:klinikku/core/theme.dart';
import 'package:klinikku/features/browse/home_screen.dart' show SpecialtyTile;

import '../fakes/browse_harness.dart';
import '../fakes/fake_patient_repository.dart';

FakePatientRepository _withVisit() => FakePatientRepository()..appointments = [fakeAppointment(startsAt: DateTime.utc(2026, 12, 14, 2))];

void main() {
  final cases = <String, ({Size size, double scale, Brightness b})>{
    '360 skala 2.0 terang': (size: const Size(360, 800), scale: 2.0, b: Brightness.light),
    '360 skala 2.0 gelap': (size: const Size(360, 800), scale: 2.0, b: Brightness.dark),
    'lanskap 844x390': (size: const Size(844, 390), scale: 1.0, b: Brightness.light),
    'tablet 1024x1366': (size: const Size(1024, 1366), scale: 1.0, b: Brightness.light),
  };
  for (final e in cases.entries) {
    for (final signedIn in [false, true]) {
      testWidgets('beranda tanpa overflow: ${e.key}${signedIn ? ' (masuk, tiket)' : ' (tamu, banner)'}', (tester) async {
        await pump(
          tester,
          size: e.value.size,
          textScale: e.value.scale,
          brightness: e.value.b,
          signedIn: signedIn,
          patient: signedIn ? _withVisit() : null,
        );
        expect(tester.takeException(), isNull);
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('tablet: grid tile dibatasi contentMaxWidth, bukan melar', (tester) async {
    await pump(tester, size: const Size(1024, 1366));
    final tiles = find.byType(SpecialtyTile);
    expect(tiles, findsWidgets);
    for (final el in tiles.evaluate()) {
      final w = (el.renderObject as RenderBox).size.width;
      expect(w * 3, lessThanOrEqualTo(contentMaxWidth));
    }
  });

  testWidgets('konten paling bawah tidak tertutup pil navigasi', (tester) async {
    await pump(tester, size: const Size(390, 700));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -6000));
    await tester.pumpAndSettle();
    final navTop = tester.getTopLeft(find.byType(FloatingNavBar)).dy;
    final last = tester.getBottomLeft(find.text('Urut dari nilai terbaik.')).dy;
    expect(last, lessThanOrEqualTo(navTop));
  });

  testWidgets('navigasi pil: label semantik, tooltip, terpilih diumumkan, target >= 48dp', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    for (final l in ['Beranda', 'Janji', 'Riwayat', 'Akun']) {
      final f = find.descendant(of: find.byType(FloatingNavBar), matching: find.byTooltip(l));
      expect(f, findsOneWidget, reason: l);
      final s = tester.getSize(f);
      expect(s.width, greaterThanOrEqualTo(48));
      expect(s.height, greaterThanOrEqualTo(48));
    }
    expect(
      tester.getSemantics(find.descendant(of: find.byType(FloatingNavBar), matching: find.bySemanticsLabel('Beranda'))),
      containsSemantics(label: 'Beranda', isButton: true, isSelected: true),
    );
    handle.dispose();
  });
}
