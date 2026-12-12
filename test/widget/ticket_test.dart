import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/theme.dart';
import 'package:klinikku/core/ticket.dart';

import '../fakes/browse_harness.dart';
import '../fakes/fake_patient_repository.dart';

Widget _host(Widget child, {double scale = 1, bool noAnim = false}) => MaterialApp(
  theme: buildTheme(Brightness.light),
  home: MediaQuery(
    data: MediaQueryData(size: const Size(360, 800), textScaler: TextScaler.linear(scale), disableAnimations: noAnim),
    child: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: child)),
  ),
);

const _ticket = QueueTicket(
  heroCaption: 'Nomor antrean Anda',
  hero: '128',
  doctor: 'dr. Ani Lubis, Sp.A (Konsultan Anak)',
  clinic: 'Klinik Utama Bunda Sejahtera Medan Selayang',
  when: 'Jumat, 11 Desember 2026, 16.00 WIB',
  bookingCode: 'ABC234',
);

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('tiket tanpa overflow pada lebar 360 skala $scale', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host(_ticket, scale: scale));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('ABC234'), findsOneWidget);
    });
  }

  testWidgets('tiket punya label semantik ringkasan', (tester) async {
    final h = tester.ensureSemantics();
    await tester.pumpWidget(_host(_ticket));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('Tiket janji.*Nomor antrean Anda: 128.*Kode booking ABC234')), findsOneWidget);
    h.dispose();
  });

  testWidgets('tanpa animasi bila gerak dikurangi: tampil penuh seketika', (tester) async {
    await tester.pumpWidget(_host(_ticket, noAnim: true));
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
    await tester.pumpWidget(_host(_ticket));
    expect(find.byType(TweenAnimationBuilder<double>), findsOneWidget);
  });

  testWidgets('beranda masuk menampilkan tiket janji berikutnya dengan jam janji', (tester) async {
    final patient = FakePatientRepository()..appointments = [fakeAppointment(startsAt: DateTime.utc(2026, 12, 14, 2))];
    await pump(tester, signedIn: true, patient: patient);
    expect(find.text('Janji berikutnya'), findsOneWidget);
    expect(find.text('09.00'), findsOneWidget);
    expect(find.byKey(const Key('booking-code')), findsOneWidget);
  });

  testWidgets('beranda tamu: sapaan dan banner tanpa tiket', (tester) async {
    await pump(tester);
    expect(find.text('Halo!'), findsOneWidget);
    expect(find.text('Janji berikutnya'), findsNothing);
  });
}
