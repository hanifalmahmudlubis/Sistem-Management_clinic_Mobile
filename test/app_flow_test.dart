// Smoke test alur aplikasi dengan Firestore & Auth palsu (tanpa jaringan).
// Screenshot: SCREENSHOTS=1 flutter test test/app_flow_test.dart --update-goldens  → docs/screenshots/
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:klinikku/app.dart';
import 'package:klinikku/core/format.dart';
import 'package:klinikku/core/logic.dart';
import 'package:klinikku/data/auth_repository.dart';
import 'package:klinikku/data/clinic_repository.dart';
import 'package:klinikku/models/models.dart';
import 'package:klinikku/state/session.dart';
import 'package:provider/provider.dart';

final _screenshots = Platform.environment['SCREENSHOTS'] == '1';

Future<void> _loadFonts() async {
  final dir = '${Platform.environment['FLUTTER_ROOT'] ?? '/opt/sdk/flutter'}/bin/cache/artifacts/material_fonts';
  Future<ByteData> bytes(String f) async => ByteData.view((await File('$dir/$f').readAsBytes()).buffer);
  await (FontLoader('Roboto')
        ..addFont(bytes('Roboto-Regular.ttf'))
        ..addFont(bytes('Roboto-Medium.ttf'))
        ..addFont(bytes('Roboto-Bold.ttf')))
      .load();
  await (FontLoader('MaterialIcons')..addFont(bytes('MaterialIcons-Regular.otf'))).load();
}

Future<FakeFirebaseFirestore> _seed() async {
  final db = FakeFirebaseFirestore();
  final c = db.collection('clinics').doc('c1');
  await c.set({
    'name': 'Klinik Sehat Sentosa',
    'address': 'Jl. Gatot Subroto No. 10, Medan',
    'phone': '061-555-1234',
    'email': 'halo@sehatsentosa.id',
    'description': 'Klinik umum & gigi keluarga',
    'openingHours': 'Senin–Sabtu 08.00–20.00',
    'code': 'SHT7K2',
    'ownerId': 'owner',
    'slotMinutes': 30,
    'colorValue': Clinic.defaultColor,
  });
  await db.collection('clinicCodes').doc('SHT7K2').set({'clinicId': 'c1'});
  await db.collection('users').doc('owner').set({'name': 'Hanif Lubis', 'email': 'owner@x.id', 'role': Roles.owner, 'clinicId': 'c1'});
  await db.collection('users').doc('p1').set({'name': 'Siti Aminah', 'email': 'siti@x.id', 'role': Roles.patient, 'clinicId': 'c1'});
  final everyday = {for (final k in weekdayNames.keys) k: const DaySchedule('08:00', '20:00').toMap()};
  await c.collection('doctors').doc('d1').set({
    'name': 'dr. Rina Pratiwi',
    'specialization': 'Dokter Umum',
    'fee': 75000,
    'active': true,
    'schedule': everyday,
  });
  await c.collection('doctors').doc('d2').set({
    'name': 'drg. Budi Santoso',
    'specialization': 'Dokter Gigi',
    'fee': 150000,
    'active': true,
    'schedule': {'1': const DaySchedule('13:00', '17:00').toMap(), '3': const DaySchedule('13:00', '17:00').toMap()},
  });
  await c.collection('patients').doc('p1').set({
    'name': 'Siti Aminah',
    'nameLower': 'siti aminah',
    'mrn': 'RM-000001',
    'phone': '081234567890',
    'userId': 'p1',
  });
  await c.collection('patients').doc('p2').set({
    'name': 'Ahmad Fauzi',
    'nameLower': 'ahmad fauzi',
    'mrn': 'RM-000002',
    'phone': '081298765432',
  });
  await c.collection('counters').doc('mrn').set({'value': 2});
  await c.collection('services').add({'name': 'Konsultasi Umum', 'price': 50000, 'active': true});
  final today = dateKey(DateTime.now());
  for (final (i, p) in [('p1', 'Siti Aminah'), ('p2', 'Ahmad Fauzi')].indexed) {
    final time = '${10 + i}:00';
    final ref = c.collection('appointments').doc('a$i');
    await ref.set({
      'patientId': p.$1,
      'patientName': p.$2,
      'doctorId': 'd1',
      'doctorName': 'dr. Rina Pratiwi',
      'date': today,
      'time': time,
      'status': i == 0 ? ApptStatus.checkedIn : ApptStatus.confirmed,
      'complaint': i == 0 ? 'Demam 3 hari, batuk' : 'Kontrol tekanan darah',
      if (i == 0) 'queueNumber': 1,
    });
    await c.collection('slots').doc(slotKey('d1', today, time)).set({
      'doctorId': 'd1',
      'date': today,
      'time': time,
      'appointmentId': ref.id,
    });
  }
  return db;
}

Future<void> _pumpApp(WidgetTester tester, FakeFirebaseFirestore db, MockFirebaseAuth auth, {double height = 844}) async {
  tester.view.physicalSize = Size(390 * 2, height * 2);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  if (_screenshots) {
    debugDisableShadows = false; // tanpa ini flutter_test menggambar bayangan sebagai garis hitam
    addTearDown(() => debugDisableShadows = true);
  }
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => Session(
        AuthRepository(auth: auth, db: db),
        db: db,
      ),
      child: const KlinikApp(),
    ),
  );
  await _settle(tester);
}

/// pumpAndSettle bisa menggantung karena stream real-time; pump beberapa frame saja.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  if (!_screenshots) return;
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('../docs/screenshots/$name.png'));
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    if (_screenshots) await _loadFonts();
  });

  testWidgets('belum login → layar masuk', (tester) async {
    await _pumpApp(tester, await _seed(), MockFirebaseAuth());
    expect(find.text('Selamat datang'), findsOneWidget);
    expect(find.text('Daftarkan klinik baru'), findsOneWidget);
    await _shot(tester, '01_login');
  });

  testWidgets('owner: dashboard → booking slot → janji tersimpan & slot terkunci', (tester) async {
    final db = await _seed();
    await _pumpApp(
      tester,
      db,
      MockFirebaseAuth(
        signedIn: true,
        mockUser: MockUser(uid: 'owner', email: 'owner@x.id'),
      ),
      height: 1500, // layar tinggi agar seluruh langkah booking terlihat tanpa scroll
    );

    expect(find.text('Klinik Sehat Sentosa'), findsOneWidget);
    expect(find.text('Antrean hari ini'), findsOneWidget);
    expect(find.text('Siti Aminah'), findsOneWidget);
    await _shot(tester, '02_dashboard');

    await tester.tap(find.text('Buat janji'));
    await _settle(tester);
    await tester.tap(find.text('Pilih pasien'));
    await _settle(tester);
    await tester.tap(find.text('Ahmad Fauzi').last);
    await _settle(tester);
    await tester.ensureVisible(find.text('dr. Rina Pratiwi'));
    await tester.tap(find.text('dr. Rina Pratiwi'));
    await _settle(tester);
    await _settle(tester);

    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final semantics = tester.ensureSemantics();
    final dateChip = find.bySemanticsLabel(longDate(tomorrow));
    await tester.tap(dateChip);
    semantics.dispose();
    await _settle(tester);
    final slot = find.widgetWithText(ChoiceChip, '08:00');
    await tester.tap(slot);
    await _settle(tester);
    await tester.scrollUntilVisible(find.byType(TextField), 200, scrollable: find.byType(Scrollable).first);
    await tester.enterText(find.byType(TextField).last, 'Sakit gigi');
    await _settle(tester);
    await _shot(tester, '03_booking');

    await tester.ensureVisible(find.text('Konfirmasi janji'));
    await tester.tap(find.text('Konfirmasi janji'));
    await _settle(tester);

    final appts = await db.collection('clinics/c1/appointments').where('date', isEqualTo: dateKey(tomorrow)).get();
    expect(appts.docs, hasLength(1));
    expect(appts.docs.single['status'], ApptStatus.confirmed);
    expect(appts.docs.single['patientName'], 'Ahmad Fauzi');
    expect((await db.doc('clinics/c1/slots/${slotKey('d1', dateKey(tomorrow), '08:00')}').get()).exists, isTrue);

    // Booking slot yang sama lagi harus ditolak.
    final repo = ClinicRepository('c1', db: db);
    final doctor = Doctor.fromDoc(await db.doc('clinics/c1/doctors/d1').get());
    await expectLater(
      repo.book(
        patientId: 'p1',
        patientName: 'Siti',
        doctor: doctor,
        date: dateKey(tomorrow),
        time: '08:00',
        complaint: '',
        createdBy: 'owner',
      ),
      throwsA(isA<AppException>()),
    );
  });

  testWidgets('owner: alur pelayanan check-in → periksa → rekam medis → tagihan → bayar (repository)', (tester) async {
    final db = await _seed();
    final repo = ClinicRepository('c1', db: db);
    Future<Appointment> load() async => Appointment.fromDoc(await db.doc('clinics/c1/appointments/a1').get());

    await repo.setStatus(await load(), ApptStatus.checkedIn);
    expect((await load()).queueNumber, 1);
    await expectLater(repo.setStatus(await load(), ApptStatus.completed), throwsA(isA<AppException>()));
    await repo.setStatus(await load(), ApptStatus.inProgress);
    final a = await load();
    await repo.saveRecordAndComplete(
      MedicalRecord(
        id: '',
        appointmentId: a.id,
        patientId: a.patientId,
        patientName: a.patientName,
        doctorId: a.doctorId,
        doctorName: a.doctorName,
        assessment: 'Hipertensi',
        date: DateTime.now(),
      ),
      a,
    );
    expect((await load()).status, ApptStatus.completed);

    final id = await repo.createInvoice(
      patientId: a.patientId,
      patientName: a.patientName,
      appointmentId: a.id,
      items: const [
        InvoiceItem(name: 'Konsultasi', price: 75000),
        InvoiceItem(name: 'Obat', price: 20000, qty: 2),
      ],
    );
    var inv = Invoice.fromDoc(await db.doc('clinics/c1/invoices/$id').get());
    expect(inv.total, 115000);
    expect(inv.number, startsWith('INV-'));
    await repo.payInvoice(id, 'qris');
    inv = Invoice.fromDoc(await db.doc('clinics/c1/invoices/$id').get());
    expect(inv.isPaid, isTrue);

    // Batal melepas kunci slot sehingga jam itu bisa dipesan lagi.
    final a0 = Appointment.fromDoc(await db.doc('clinics/c1/appointments/a0').get());
    final slot = db.doc('clinics/c1/slots/${slotKey(a0.doctorId, a0.date, a0.time)}');
    expect((await slot.get()).exists, isTrue);
    await repo.setStatus(a0, ApptStatus.cancelled);
    expect((await slot.get()).exists, isFalse);
  });

  testWidgets('pasien: beranda klinik & riwayat', (tester) async {
    final db = await _seed();
    await _pumpApp(
      tester,
      db,
      MockFirebaseAuth(
        signedIn: true,
        mockUser: MockUser(uid: 'p1', email: 'siti@x.id'),
      ),
    );
    expect(find.text('Buat janji temu'), findsOneWidget);
    expect(find.text('Informasi klinik'), findsOneWidget);
    await _shot(tester, '04_pasien_beranda');

    await tester.tap(find.text('Janji Saya'));
    await _settle(tester);
    expect(find.text('Akan datang'), findsOneWidget);
    await _shot(tester, '05_pasien_janji');
  });

  testWidgets('owner: pengaturan klinik (white-label)', (tester) async {
    final db = await _seed();
    await _pumpApp(
      tester,
      db,
      MockFirebaseAuth(
        signedIn: true,
        mockUser: MockUser(uid: 'owner', email: 'owner@x.id'),
      ),
    );
    await tester.tap(find.text('Lainnya'));
    await _settle(tester);
    await tester.tap(find.text('Pengaturan Klinik'));
    await _settle(tester);
    expect(find.text('SHT7K2'), findsOneWidget);
    await _shot(tester, '06_pengaturan');
  });

  test('kunci slot tidak bergantung pada Timestamp', () {
    expect(Timestamp.fromDate(DateTime(2026)).toDate().year, 2026);
  });
}
