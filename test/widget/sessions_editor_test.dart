import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/errors.dart';
import 'package:klinikku/features/clinic/sessions_editor.dart';
import 'package:klinikku/models/clinic.dart' show TimeRange;

import '../fakes/fake_clinic_repository.dart';

Future<void> pumpEditor(WidgetTester tester, FakeClinicRepository repo) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: WeeklyHoursEditor(
          initial: repo.sessions,
          onSave: (h) => repo.saveDoctorSessions('d1', h),
        ),
      ),
    ),
  ));
}

List<String> labels(FakeClinicRepository repo) => [for (final r in repo.sessions[1]!) r.label];

Future<void> save(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('save_hours')));
  await tester.tap(find.byKey(const Key('save_hours')));
  await tester.pumpAndSettle();
}

void main() {
  group('jadwal dokter tersimpan atomik lewat save_doctor_sessions', () {
    testWidgets('menyimpan ulang jadwal yang sama berhasil', (tester) async {
      final repo = FakeClinicRepository()
        ..sessions = {
          1: [const TimeRange('08:00', '12:00'), const TimeRange('13:00', '16:00')],
        };
      await pumpEditor(tester, repo);
      await save(tester);
      expect(find.text('Jadwal tersimpan.'), findsOneWidget);
      expect(labels(repo), ['08.00–12.00', '13.00–16.00']);
    });

    testWidgets('memperluas Senin 08-12 menjadi 08-13 berhasil', (tester) async {
      final repo = FakeClinicRepository()
        ..sessions = {
          1: [const TimeRange('08:00', '12:00')],
        };
      await pumpEditor(tester, repo);
      await tester.enterText(find.byType(TextFormField).at(1), '13:00');
      await save(tester);
      expect(find.text('Jadwal tersimpan.'), findsOneWidget);
      expect(labels(repo), ['08.00–13.00']);
    });

    testWidgets('sesi bertumpuk ditolak dengan pesan Indonesia dan jadwal lama tetap', (tester) async {
      final repo = FakeClinicRepository()
        ..sessions = {
          1: [const TimeRange('08:00', '12:00')],
        };
      await pumpEditor(tester, repo);
      await tester.tap(find.byKey(const Key('add_1')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(2), '11:00');
      await tester.enterText(find.byType(TextFormField).at(3), '13:00');
      await save(tester);
      expect(find.text('Senin: rentang jam tumpang tindih.'), findsOneWidget);
      expect(labels(repo), ['08.00–12.00']);
    });

    testWidgets('penolakan server (schedule_overlap) tampil sebagai pesan Indonesia', (tester) async {
      final repo = FakeClinicRepository()
        ..sessions = {
          1: [const TimeRange('08:00', '12:00')],
        }
        ..failWith = businessError('schedule_overlap');
      await pumpEditor(tester, repo);
      await save(tester);
      expect(find.text('Ada sesi yang bertumpuk pada hari yang sama.'), findsOneWidget);
    });
  });

  group('repositori palsu meniru aturan database', () {
    test('sesi bertumpuk: schedule_overlap, jadwal lama tidak berubah', () async {
      final repo = FakeClinicRepository()
        ..sessions = {
          1: [const TimeRange('08:00', '12:00')],
        };
      await expectLater(
        repo.saveDoctorSessions('d1', {
          1: [const TimeRange('08:00', '12:00'), const TimeRange('11:00', '13:00')],
        }),
        throwsA(isA<AppException>()
            .having((e) => e.code, 'code', 'schedule_overlap')
            .having((e) => e.message, 'message', 'Ada sesi yang bertumpuk pada hari yang sama.')),
      );
      expect(labels(repo), ['08.00–12.00']);
    });

    test('sesi bersambung diterima; jam mulai >= selesai ditolak invalid_schedule', () async {
      final repo = FakeClinicRepository();
      await repo.saveDoctorSessions('d1', {
        1: [const TimeRange('08:00', '12:00'), const TimeRange('12:00', '13:00')],
      });
      expect(repo.sessions[1], hasLength(2));
      await expectLater(
        repo.saveDoctorSessions('d1', {
          2: [const TimeRange('12:00', '12:00')],
        }),
        throwsA(isA<AppException>().having((e) => e.code, 'code', 'invalid_schedule')),
      );
    });
  });
}
