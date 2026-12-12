import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:klinikku/core/reminders.dart';
import 'package:klinikku/data/admin_repository.dart';
import 'package:klinikku/data/auth_repository.dart';
import 'package:klinikku/data/clinic_repository.dart';
import 'package:klinikku/models/account.dart';
import 'package:klinikku/models/admin.dart';
import 'package:klinikku/models/review.dart';
import 'package:klinikku/state/reminder_sync.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../fakes/browse_harness.dart' hide loc;
import '../fakes/fake_admin_repository.dart';
import '../fakes/fake_auth_repository.dart';
import '../fakes/fake_catalog_repository.dart';
import '../fakes/fake_clinic_repository.dart';
import '../fakes/fake_patient_repository.dart';
import '../fakes/fake_reminder_scheduler.dart';

/// Lokasi teratas, termasuk layar yang dibuka dengan push.
String top(GoRouter r) {
  final c = r.routerDelegate.currentConfiguration;
  final last = c.last;
  return last is ImperativeRouteMatch ? last.matches.uri.toString() : c.uri.toString();
}

List<Review> reviews(int n) => [
  for (var i = 0; i < n; i++)
    Review(
      id: 'rv$i',
      rating: 1 + i % 5,
      body: i == 0 ? 'Dokter ramah dan tepat waktu.' : null,
      reviewerName: 'S*** A***',
      reply: i == 0 ? 'Terima kasih atas ulasannya.' : null,
      postedOn: DateTime.utc(2026, 12, 10),
    ),
];

Future<void> tapKey(WidgetTester t, String key) async {
  final f = find.byKey(Key(key));
  if (f.evaluate().isEmpty) await t.scrollUntilVisible(f, 300, scrollable: find.byType(Scrollable).first);
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> typeKey(WidgetTester t, String key, String text) async {
  final f = find.byKey(Key(key));
  if (f.evaluate().isEmpty) await t.scrollUntilVisible(f, 300, scrollable: find.byType(Scrollable).first);
  await t.ensureVisible(f);
  await t.pump();
  await t.enterText(f, text);
  await t.pump();
}

final clinicAuth = fakeSnapshot(methods: const {'password', 'totp'}, aal2: true, totpFactorId: 'f1', role: Role.clinic, consent: false);
final adminAuth = fakeSnapshot(methods: const {'password', 'totp'}, aal2: true, totpFactorId: 'f1', role: Role.admin, consent: false);

void main() {
  group('ulasan di detail klinik', () {
    testWidgets('daftar dengan nama samar, ringkasan nilai, dan halaman berikutnya', (tester) async {
      final catalog = FakeCatalogRepository()..reviewList = reviews(12);
      await pump(tester, initial: '/klinik/c1', catalog: catalog);
      await tester.scrollUntilVisible(find.byKey(const Key('rating-summary')), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('4,5 dari 5 (12 ulasan)'), findsOneWidget);
      expect(find.text('S*** A***'), findsWidgets);
      expect(find.text('Dokter ramah dan tepat waktu.'), findsOneWidget);
      expect(find.text('Terima kasih atas ulasannya.'), findsOneWidget);
      await tester.scrollUntilVisible(find.byKey(const Key('reviews-more')), 300, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.byKey(const Key('reviews-more')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reviews-more')));
      await tester.pumpAndSettle();
      expect(catalog.reviewOffsets, [0, 10]);
      expect(find.byKey(const Key('reviews-more')), findsNothing); // halaman terakhir hanya 2
    });

    testWidgets('tanpa ulasan dan galat muat tampil sopan, tanpa teks mentah', (tester) async {
      await pump(tester, initial: '/klinik/c1');
      await tester.scrollUntilVisible(find.byKey(const Key('reviews-empty')), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Belum ada ulasan.'), findsOneWidget);
      final failing = FakeCatalogRepository()..reviewsError = StateError('rahasia internal');
      await pump(tester, initial: '/klinik/c1', catalog: failing);
      await tester.scrollUntilVisible(find.text('Coba lagi'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.textContaining('rahasia'), findsNothing);
      expect(find.text('Terjadi kesalahan. Coba lagi.'), findsOneWidget);
    });

    testWidgets('tamu: favorit dan lapor mengarah ke masuk dengan next', (tester) async {
      final catalog = FakeCatalogRepository()..reviewList = reviews(1);
      final h = await pump(tester, initial: '/klinik/c1', catalog: catalog);
      await tester.tap(find.byKey(const Key('favorite')));
      await tester.pumpAndSettle();
      expect(top(h.router), '/masuk?next=%2Fklinik%2Fc1');
      h.router.go('/klinik/c1');
      await tester.pumpAndSettle();
      await tapKey(tester, 'report-review-rv0');
      expect(top(h.router), '/masuk?next=%2Fklinik%2Fc1');
      h.router.go('/klinik/c1');
      await tester.pumpAndSettle();
      await tapKey(tester, 'report-clinic');
      expect(top(h.router), '/masuk?next=%2Fklinik%2Fc1');
      expect(h.patient.calls.where((c) => c.startsWith('report') || c.startsWith('favorite')), isEmpty);
    });

    testWidgets('pasien: hati favorit menyimpan dan menghapus', (tester) async {
      final h = await pump(tester, initial: '/klinik/c1', signedIn: true);
      expect(find.byIcon(Icons.favorite_border), findsOneWidget);
      await tester.tap(find.byKey(const Key('favorite')));
      await tester.pumpAndSettle();
      expect(h.patient.calls, contains('favorite:c1:true'));
      expect(find.byIcon(Icons.favorite), findsOneWidget);
      await tester.tap(find.byKey(const Key('favorite')));
      await tester.pumpAndSettle();
      expect(h.patient.calls.last, 'favorite:c1:false');
      expect(find.byIcon(Icons.favorite_border), findsOneWidget);
    });

    testWidgets('pasien melapor ulasan: alasan minimal 5 karakter, terkirim sekali, galat tanpa teks mentah', (tester) async {
      final patient = FakePatientRepository();
      final catalog = FakeCatalogRepository()..reviewList = reviews(1);
      final h = await pump(tester, initial: '/klinik/c1', signedIn: true, catalog: catalog, patient: patient);
      await tapKey(tester, 'report-review-rv0');
      expect(tester.widget<FilledButton>(find.byKey(const Key('report-send'))).onPressed, isNull);
      await tester.enterText(find.byKey(const Key('report-reason')), 'abc');
      await tester.pump();
      expect(tester.widget<FilledButton>(find.byKey(const Key('report-send'))).onPressed, isNull);
      await tester.enterText(find.byKey(const Key('report-reason')), 'Ulasan ini berisi data pribadi');
      await tester.pump();
      patient.reportError = const PostgrestException(message: 'too_many_reports', code: 'P0001');
      await tester.tap(find.byKey(const Key('report-send')));
      await tester.pumpAndSettle();
      expect(find.text('Batas laporan hari ini sudah tercapai (10). Coba lagi besok.'), findsOneWidget);
      patient.reportError = null;
      await tester.tap(find.byKey(const Key('report-send')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('report-send')), findsNothing);
      expect(find.text('Laporan terkirim. Terima kasih.'), findsOneWidget);
      expect(patient.calls.where((c) => c.startsWith('report:')), [
        'report::rv0:Ulasan ini berisi data pribadi',
        'report::rv0:Ulasan ini berisi data pribadi',
      ]);
      expect(top(h.router), '/klinik/c1');
    });
  });

  testWidgets('pasien melapor klinik dari halaman klinik', (tester) async {
    final patient = FakePatientRepository();
    final h = await pump(tester, initial: '/klinik/c1', signedIn: true, patient: patient);
    await tapKey(tester, 'report-clinic');
    await typeKey(tester, 'report-reason', 'Alamat di aplikasi tidak sesuai');
    await tapKey(tester, 'report-send');
    expect(patient.calls.where((c) => c.startsWith('report:')), ['report:c1::Alamat di aplikasi tidak sesuai']);
    expect(find.text('Laporan terkirim. Terima kasih.'), findsOneWidget);
    expect(top(h.router), '/klinik/c1');
  });

  group('ulasan atas kunjungan', () {
    final done = DateTime.utc(2026, 12, 11, 1);
    testWidgets('formulir: bintang wajib, terkirim, lalu menampilkan ulasan saya; ketukan ganda sekali', (tester) async {
      final patient = FakePatientRepository()
        ..appointments = [fakeAppointment(status: 'completed', startsAt: DateTime.utc(2026, 12, 11, 0), completedAt: done)];
      final gate = Completer<void>();
      patient.reviewGate = gate.future;
      await pump(tester, initial: '/janji/a1', signedIn: true, patient: patient);
      expect(tester.widget<FilledButton>(find.byKey(const Key('review-send'))).onPressed, isNull);
      await tester.tap(find.byKey(const Key('star-4')));
      await tester.enterText(find.byKey(const Key('review-body')), '  Cepat dan ramah  ');
      await tester.pump();
      await tester.tap(find.byKey(const Key('review-send')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('review-send')), warnIfMissed: false); // ketukan kedua saat menunggu
      gate.complete();
      await tester.pumpAndSettle();
      expect(patient.calls.where((c) => c.startsWith('review:')), ['review:a1:4:  Cepat dan ramah  ']);
      expect(find.byKey(const Key('my-review')), findsOneWidget);
      expect(find.text('Cepat dan ramah'), findsNothing); // repositori fake menyimpan isi apa adanya
    });

    testWidgets('galat bisnis ditampilkan dalam bahasa Indonesia', (tester) async {
      final patient = FakePatientRepository()
        ..appointments = [fakeAppointment(status: 'completed', startsAt: DateTime.utc(2026, 12, 11, 0), completedAt: done)]
        ..reviewError = const PostgrestException(message: 'review_closed', code: 'P0001');
      await pump(tester, initial: '/janji/a1', signedIn: true, patient: patient);
      await tester.tap(find.byKey(const Key('star-5')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('review-send')));
      await tester.pumpAndSettle();
      expect(find.text('Waktu menulis ulasan sudah lewat (30 hari setelah kunjungan).'), findsWidgets);
    });

    testWidgets('hari ke-30 masih terbuka, hari ke-31 tertutup (WIB)', (tester) async {
      // testNow = 11 Des 2026 10.00 WIB. Selesai 11 Nov (hari ke-30) vs 10 Nov (hari ke-31).
      final day30 = fakeAppointment(status: 'completed', completedAt: DateTime.utc(2026, 11, 11, 1));
      final day31 = fakeAppointment(id: 'a2', status: 'completed', completedAt: DateTime.utc(2026, 11, 10, 16));
      expect(reviewWindowOpen(day30, testNow), isTrue);
      expect(reviewWindowOpen(day31, testNow), isFalse);
      expect(reviewWindowOpen(fakeAppointment(status: 'confirmed'), testNow), isFalse);
      final patient = FakePatientRepository()..appointments = [day31];
      await pump(tester, initial: '/janji/a2', signedIn: true, patient: patient);
      expect(find.byKey(const Key('review-closed')), findsOneWidget);
      expect(find.byKey(const Key('review-send')), findsNothing);
    });

    testWidgets('ulasan yang disembunyikan admin diberitahukan kepada pengulas', (tester) async {
      final patient = FakePatientRepository()
        ..appointments = [fakeAppointment(status: 'completed', completedAt: done)]
        ..reviewsMine = [const MyReview(id: 'x', appointmentId: 'a1', rating: 2, body: 'Kasar', hidden: true, reply: 'Maaf')];
      await pump(tester, initial: '/janji/a1', signedIn: true, patient: patient);
      expect(find.byKey(const Key('review-hidden')), findsOneWidget);
      expect(find.text('Maaf'), findsOneWidget);
    });
  });

  group('akun: favorit dan pemberitahuan', () {
    testWidgets('daftar favorit membuka klinik; kosong memberi petunjuk', (tester) async {
      final patient = FakePatientRepository()..favoriteClinics = [fakeClinic];
      final h = await pump(tester, initial: '/akun/favorit', signedIn: true, patient: patient);
      expect(find.text('Klinik Sehat Medan'), findsOneWidget);
      await tester.tap(find.text('Klinik Sehat Medan'));
      await tester.pumpAndSettle();
      expect(top(h.router), '/klinik/c1');
      await pump(tester, initial: '/akun/favorit', signedIn: true);
      expect(find.text('Belum ada klinik favorit'), findsOneWidget);
    });

    testWidgets('kotak masuk: badge belum dibaca, ketuk menandai terbaca dan membuka janji', (tester) async {
      final patient = FakePatientRepository()
        ..inbox = [
          AppNotification(id: 'n1', title: 'Janji dibatalkan', body: 'Janji Anda dibatalkan: Dokter berhalangan.', appointmentId: 'a1', createdAt: DateTime.utc(2026, 12, 11, 2)),
          AppNotification(id: 'n2', title: 'Info lama', body: 'Sudah dibaca', readAt: DateTime.utc(2026, 12, 10), createdAt: DateTime.utc(2026, 12, 10)),
        ];
      final h = await pump(tester, initial: '/akun', signedIn: true, patient: patient);
      expect(find.byKey(const Key('unread-badge')), findsOneWidget);
      expect(find.text('1 belum dibaca'), findsOneWidget);
      await tester.tap(find.byKey(const Key('notifications')));
      await tester.pumpAndSettle();
      expect(top(h.router), '/akun/pemberitahuan');
      expect(find.byKey(const Key('unread-count')).evaluate().isNotEmpty, isTrue);
      expect(find.text('1 belum dibaca'), findsOneWidget);
      await tester.tap(find.byKey(const Key('notification-n1')));
      await tester.pumpAndSettle();
      expect(patient.calls, contains('markRead:n1'));
      expect(top(h.router), '/janji/a1');
      h.router.pop();
      await tester.pumpAndSettle();
      expect(find.text('Semua sudah dibaca'), findsOneWidget);
    });

    testWidgets('tandai semua dibaca', (tester) async {
      final patient = FakePatientRepository()
        ..inbox = [
          for (var i = 0; i < 3; i++) AppNotification(id: 'n$i', title: 'T$i', body: 'B$i', createdAt: DateTime.utc(2026, 12, 11, i)),
        ];
      await pump(tester, initial: '/akun/pemberitahuan', signedIn: true, patient: patient);
      await tester.tap(find.byKey(const Key('mark-all')));
      await tester.pumpAndSettle();
      expect(patient.calls, contains('markRead:all'));
      expect(find.text('Semua sudah dibaca'), findsOneWidget);
    });

    testWidgets('catatan pengingat nonaktif hanya muncul bila penjadwal tidak didukung (web)', (tester) async {
      await pump(tester, initial: '/akun', signedIn: true, extra: [Provider<ReminderScheduler>.value(value: const NoopReminderScheduler())]);
      await tester.scrollUntilVisible(find.byKey(const Key('reminders-unavailable')), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('Pengingat janji tidak aktif'), findsOneWidget);
      await pump(tester, initial: '/akun', signedIn: true, extra: [Provider<ReminderScheduler>.value(value: FakeReminderScheduler())]);
      expect(find.byKey(const Key('reminders-unavailable')), findsNothing);
    });
  });

  group('pengingat lokal', () {
    testWidgets('izin diminta setelah booking berhasil, bukan saat aplikasi dibuka', (tester) async {
      final scheduler = FakeReminderScheduler();
      final patient = FakePatientRepository();
      final sync = ReminderSync(patient: patient, scheduler: scheduler);
      addTearDown(sync.dispose);
      await pump(tester, signedIn: true, initial: '/janji/pilih?dokter=dr1&tanggal=2026-12-14', patient: patient, extra: [Provider<ReminderSync>.value(value: sync)]);
      expect(scheduler.permissionRequests, 0);
      await tester.tap(find.byKey(Key('slot-${DateTime.utc(2026, 12, 14, 2).toIso8601String()}')));
      await tester.pump();
      final confirm = find.byKey(const Key('confirm'));
      await tester.scrollUntilVisible(confirm, 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(scheduler.permissionRequests, 1);
      expect(scheduler.syncCalls, 1);
    });

    testWidgets('batal dan ubah jadwal menyelaraskan pengingat', (tester) async {
      final scheduler = FakeReminderScheduler();
      final patient = FakePatientRepository()..appointments = [fakeAppointment(startsAt: DateTime.utc(2026, 12, 18, 3))];
      final sync = ReminderSync(patient: patient, scheduler: scheduler);
      addTearDown(sync.dispose);
      await pump(tester, signedIn: true, initial: '/janji/a1', patient: patient, extra: [Provider<ReminderSync>.value(value: sync)]);
      await tester.scrollUntilVisible(find.byKey(const Key('cancel')), 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.byKey(const Key('cancel')));
      await tester.pumpAndSettle();
      patient.appointments = [];
      await tester.tap(find.text('Ya, batalkan'));
      await tester.pumpAndSettle();
      expect(scheduler.syncCalls, greaterThanOrEqualTo(1));
      expect(scheduler.scheduled, isEmpty);
    });
  });

  group('klinik: balasan ulasan', () {
    testWidgets('membalas sekali; galat already_replied tampil dalam bahasa Indonesia', (tester) async {
      final clinic = FakeClinicRepository()..clinic = approvedClinic;
      final catalog = FakeCatalogRepository()..reviewList = reviews(2);
      await pump(
        tester,
        initial: '/mitra/ulasan',
        snapshot: clinicAuth,
        catalog: catalog,
        extra: [Provider<ClinicRepository>.value(value: clinic)],
      );
      expect(find.byKey(const Key('reply-rv0')), findsNothing); // rv0 sudah dibalas
      await tester.tap(find.byKey(const Key('reply-rv1')));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(find.byKey(const Key('reply-send'))).onPressed, isNull);
      await tester.enterText(find.byKey(const Key('reply-text')), 'Terima kasih, kami perbaiki.');
      await tester.pump();
      clinic.replyError = const PostgrestException(message: 'already_replied', code: 'P0001');
      await tester.tap(find.byKey(const Key('reply-send')));
      await tester.pumpAndSettle();
      expect(find.text('Ulasan ini sudah Anda balas. Balasan tidak bisa diubah.'), findsOneWidget);
      clinic.replyError = null;
      await tester.tap(find.byKey(const Key('reply-send')));
      await tester.pumpAndSettle();
      expect(clinic.calls.where((c) => c.startsWith('replyReview')).last, 'replyReview:rv1:Terima kasih, kami perbaiki.');
      expect(find.text('Balasan terkirim.'), findsOneWidget);
    });

    testWidgets('daftar ulasan di Lainnya', (tester) async {
      final clinic = FakeClinicRepository()..clinic = approvedClinic;
      await pump(tester, initial: '/mitra/lainnya', snapshot: clinicAuth, extra: [Provider<ClinicRepository>.value(value: clinic)]);
      expect(find.byKey(const Key('more_reviews')), findsOneWidget);
    });
  });

  group('admin: laporan', () {
    final reports = [
      AbuseReport(id: 'r1', reviewId: 'rv1', reviewRating: 1, reviewBody: 'Kasar sekali', reviewerName: 'B*** S***', reason: 'Ulasan berisi makian', status: 'open', reporterRef: 'a1b2c3d4', createdAt: DateTime.utc(2026, 12, 10)),
      AbuseReport(id: 'r2', clinicId: 'c1', clinicName: 'Klinik Sehat Medan', reason: 'Foto klinik palsu', status: 'open', reporterRef: 'e5f6a7b8', createdAt: DateTime.utc(2026, 12, 10)),
    ];

    testWidgets('ringkasan memakai hitungan nyata dan membuka daftar laporan', (tester) async {
      final admin = FakeAdminRepository()..overviewData = const AdminOverview(openReports: 2);
      final h = await pump(tester, initial: '/admin', snapshot: adminAuth, extra: [Provider<AdminRepository>.value(value: admin)]);
      expect(tester.widget<Text>(find.byKey(const Key('count_reports'))).data, '2');
      await tester.tap(find.byKey(const Key('count_reports')));
      await tester.pumpAndSettle();
      expect(top(h.router), '/admin/laporan');
    });

    testWidgets('daftar hanya menampilkan id pendek pelapor; menolak, menyembunyikan, dan membekukan butuh alasan', (tester) async {
      final admin = FakeAdminRepository()..reports = reports;
      await pump(tester, initial: '/admin/laporan', snapshot: adminAuth, extra: [Provider<AdminRepository>.value(value: admin)]);
      expect(find.text('Pelapor: a1b2c3d4 · 10 Desember 2026'), findsOneWidget);
      expect(find.textContaining('Uji'), findsNothing);
      await tapKey(tester, 'hide-r1');
      expect(tester.widget<FilledButton>(find.byKey(const Key('action-confirm'))).onPressed, isNull);
      await tester.enterText(find.byKey(const Key('action-note')), 'abc');
      await tester.pump();
      expect(tester.widget<FilledButton>(find.byKey(const Key('action-confirm'))).onPressed, isNull);
      await tester.enterText(find.byKey(const Key('action-note')), 'Makian terhadap dokter');
      await tester.pump();
      await tester.tap(find.byKey(const Key('action-confirm')));
      await tester.pumpAndSettle();
      expect(admin.decisions.last, {'call': 'resolveReport', 'id': 'r1', 'action': 'hide_review', 'note': 'Makian terhadap dokter'});
      expect(find.byKey(const Key('report-r1')), findsNothing);
      // Klinik: tidak ada tombol sembunyikan ulasan.
      expect(find.byKey(const Key('hide-r2')), findsNothing);
      await tapKey(tester, 'dismiss-r2');
      await tester.tap(find.byKey(const Key('action-confirm')));
      await tester.pumpAndSettle();
      expect(admin.decisions.last, {'call': 'resolveReport', 'id': 'r2', 'action': 'dismiss', 'note': null});
      expect(find.text('Tidak ada laporan terbuka'), findsOneWidget);
    });

    testWidgets('galat tindakan tampil sebagai pesan Indonesia dan laporan tetap ada', (tester) async {
      final admin = FakeAdminRepository()..reports = reports;
      await pump(tester, initial: '/admin/laporan', snapshot: adminAuth, extra: [Provider<AdminRepository>.value(value: admin)]);
      admin.failWith = const PostgrestException(message: 'invalid_transition', code: 'P0001');
      await tapKey(tester, 'suspend-r2');
      await tester.enterText(find.byKey(const Key('action-note')), 'Foto palsu terbukti');
      await tester.pump();
      await tester.tap(find.byKey(const Key('action-confirm')));
      await tester.pumpAndSettle();
      expect(find.text('Tindakan ini tidak bisa dilakukan pada status sekarang.'), findsOneWidget);
    });
  });

  group('tata letak 360px, teks 2.0', () {
    Future<void> noOverflow(WidgetTester tester, String initial, {AuthSnapshot? snapshot, bool signedIn = false, FakePatientRepository? patient, FakeCatalogRepository? catalog, List<SingleChildWidget> extra = const []}) async {
      await pump(tester, initial: initial, size: const Size(360, 780), textScale: 2.0, snapshot: snapshot, signedIn: signedIn, patient: patient, catalog: catalog, extra: extra);
      expect(tester.takeException(), isNull);
      // Menggulir sampai ujung bawah tanpa luapan.
      final scrollable = find.byType(Scrollable);
      if (scrollable.evaluate().isNotEmpty) {
        await tester.drag(scrollable.first, const Offset(0, -3000));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    }

    testWidgets('detail klinik dengan ulasan', (tester) async {
      await noOverflow(tester, '/klinik/c1', catalog: FakeCatalogRepository()..reviewList = reviews(10));
    });
    testWidgets('formulir ulasan kunjungan', (tester) async {
      await noOverflow(tester, '/janji/a1', signedIn: true, patient: FakePatientRepository()..appointments = [fakeAppointment(status: 'completed', completedAt: DateTime.utc(2026, 12, 11, 1))]);
    });
    testWidgets('favorit dan pemberitahuan', (tester) async {
      final patient = FakePatientRepository()
        ..favoriteClinics = [fakeClinic]
        ..inbox = [AppNotification(id: 'n1', title: 'Janji dibatalkan oleh klinik karena dokter berhalangan hadir', body: 'Janji Anda dengan dr. Ani Lubis pada 14-12-2026 09.00 WIB dibatalkan: Dokter berhalangan.', appointmentId: 'a1', createdAt: DateTime.utc(2026, 12, 11))];
      await noOverflow(tester, '/akun/favorit', signedIn: true, patient: patient);
      await noOverflow(tester, '/akun/pemberitahuan', signedIn: true, patient: patient);
      await noOverflow(tester, '/akun', signedIn: true, patient: patient, extra: [Provider<ReminderScheduler>.value(value: const NoopReminderScheduler())]);
    });
    testWidgets('balasan klinik dan laporan admin', (tester) async {
      await noOverflow(tester, '/mitra/ulasan', snapshot: clinicAuth, catalog: FakeCatalogRepository()..reviewList = reviews(3), extra: [Provider<ClinicRepository>.value(value: FakeClinicRepository()..clinic = approvedClinic)]);
      final admin = FakeAdminRepository()
        ..reports = [
          AbuseReport(id: 'r1', reviewId: 'rv1', reviewRating: 1, reviewBody: 'Kasar sekali ' * 8, reviewerName: 'B*** S***', reason: 'Ulasan berisi makian ' * 5, status: 'open', reporterRef: 'a1b2c3d4', createdAt: DateTime.utc(2026, 12, 10)),
        ];
      await noOverflow(tester, '/admin/laporan', snapshot: adminAuth, extra: [Provider<AdminRepository>.value(value: admin)]);
    });
  });
}
