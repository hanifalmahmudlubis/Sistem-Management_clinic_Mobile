import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'dart:typed_data';

import 'package:klinikku/core/links.dart';
import 'package:klinikku/core/nav.dart';
import 'package:klinikku/core/prescription_pdf.dart';
import 'package:klinikku/core/theme.dart';
import 'package:klinikku/data/auth_repository.dart';
import 'package:klinikku/data/catalog_repository.dart';
import 'package:klinikku/data/patient_repository.dart';
import 'package:klinikku/router.dart';
import 'package:klinikku/state/booking_draft.dart';
import 'package:klinikku/state/session.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../fakes/fake_auth_repository.dart';
import '../fakes/fake_catalog_repository.dart';
import '../fakes/fake_patient_repository.dart';

String loc(GoRouter r) => r.routeInformationProvider.value.uri.toString();

class Harness {
  final GoRouter router;
  final FakeCatalogRepository catalog;
  final FakeAuthRepository auth;
  final List<Uri> opened;
  final FakePatientRepository patient;
  final BookingDraft draft;
  final MemoryDraftStore store;
  final Session session;
  final List<({Uint8List bytes, String filename})> shared;
  Harness(this.router, this.catalog, this.auth, this.opened, this.patient, this.draft, this.store, this.session, this.shared);
}

/// Waktu tetap untuk tes: Jumat 11 Desember 2026 10.00 WIB.
final testNow = DateTime.utc(2026, 12, 11, 3);

Future<Harness> pump(
  WidgetTester tester, {
  UrlOpener? opener,
  String initial = '/',
  Size size = const Size(400, 900),
  double textScale = 1.0,
  FakeCatalogRepository? catalog,
  bool signedIn = false,
  Brightness brightness = Brightness.light,
  FakePatientRepository? patient,
  MemoryDraftStore? store,
  AuthSnapshot? snapshot,
  DateTime Function()? clock,
  List<SingleChildWidget> extra = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = catalog ?? FakeCatalogRepository();
  final auth = FakeAuthRepository();
  if (signedIn) auth.snapshot = fakeSnapshot();
  if (snapshot != null) auth.snapshot = snapshot;
  final patientRepo = patient ?? FakePatientRepository();
  final draftStore = store ?? MemoryDraftStore();
  final shared = <({Uint8List bytes, String filename})>[];
  final opened = <Uri>[];
  final session = Session(auth);
  final draft = BookingDraft(store: draftStore, clock: clock ?? () => testNow)..attach(session);
  final router = buildRouter(session, initialLocation: initial, clock: clock ?? () => testNow);
  addTearDown(router.dispose);
  addTearDown(session.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<AuthRepository>.value(value: auth),
        Provider<CatalogRepository>.value(value: repo),
        Provider<PatientRepository>.value(value: patientRepo),
        ...extra,
        ChangeNotifierProvider<BookingDraft>.value(value: draft),
        Provider<PdfSharer>.value(
          value: (bytes, filename) async => shared.add((bytes: bytes, filename: filename)),
        ),
        Provider<UrlOpener>.value(
          value:
              opener ??
              (u) async {
                opened.add(u);
                return true;
              },
        ),
        ChangeNotifierProvider<Session>.value(value: session),
      ],
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        routerConfig: router,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: brightness == Brightness.dark
            ? ThemeMode.dark
            : ThemeMode.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return Harness(router, repo, auth, opened, patientRepo, draft, draftStore, session, shared);
}

/// Item navigasi bawah (pil mengambang tanpa label tampak) dicari lewat tooltip-nya.
Finder navLabel(String t) => find.descendant(of: find.byType(FloatingNavBar), matching: find.byTooltip(t));
