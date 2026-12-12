import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:klinikku/core/links.dart';
import 'package:klinikku/core/nav.dart';
import 'package:klinikku/core/prescription_pdf.dart';
import 'package:klinikku/data/auth_repository.dart';
import 'package:klinikku/data/catalog_repository.dart';
import 'package:klinikku/data/clinic_repository.dart';
import 'package:klinikku/data/patient_repository.dart';
import 'package:klinikku/features/clinic/scanner_view.dart';
import 'package:klinikku/models/account.dart';
import 'package:klinikku/models/clinic_ops.dart';
import 'package:klinikku/models/partner.dart';
import 'package:klinikku/router.dart';
import 'package:klinikku/state/booking_draft.dart';
import 'package:klinikku/state/session.dart';
import 'package:mobile_scanner/mobile_scanner.dart' show MobileScannerErrorCode;
import 'package:provider/provider.dart';

import '../fakes/fake_auth_repository.dart';
import '../fakes/fake_catalog_repository.dart';
import '../fakes/fake_clinic_repository.dart';
import '../fakes/fake_patient_repository.dart';

String loc(GoRouter r) => r.routerDelegate.currentConfiguration.uri.toString();

/// Jumat 11 Desember 2026 10.00 WIB.
final now0 = DateTime.utc(2026, 12, 11, 3);

AuthSnapshot clinicSnapshot() =>
    fakeSnapshot(methods: const {'password', 'totp'}, aal2: true, totpFactorId: 'f1', role: Role.clinic, consent: false);

final _sipExp = DateTime.utc(2030, 1, 1);
final doctorA = StaffDoctor(
  id: 'd1',
  name: 'dr. Andalas',
  specialtyId: 1,
  specialty: 'Umum',
  fee: 150000,
  slotMinutes: 15,
  status: DoctorStatus.approved,
  email: 'a@uji.test',
  sip: 'UJI/SIP/1',
  sipExpiresOn: _sipExp,
);
final doctorB = const StaffDoctor(
  id: 'd2',
  name: 'dr. Barus',
  specialtyId: 1,
  specialty: 'Umum',
  fee: 0,
  status: DoctorStatus.approved,
);

ClinicAppointment appt(
  String id, {
  String doctor = 'd1',
  String doctorName = 'dr. Andalas',
  String name = 'Siti Uji',
  String? phone = '081234567890',
  DateTime? at,
  String status = 'confirmed',
  bool walkIn = false,
  int? queueNo,
  String? cancelReason,
}) {
  final s = at ?? now0.add(const Duration(hours: 1));
  return ClinicAppointment(
    id: id,
    doctorId: doctor,
    doctorName: doctorName,
    patientName: name,
    patientPhone: phone,
    startsAt: s,
    endsAt: s.add(const Duration(minutes: 15)),
    status: status,
    isWalkIn: walkIn,
    queueNo: queueNo,
    cancelReason: cancelReason,
  );
}

class H {
  final GoRouter router;
  final FakeClinicRepository repo;
  final List<Uri> opened;
  final List<ValueChanged<String>> scans;
  H(this.router, this.repo, this.opened, this.scans);
}

FakeClinicRepository approvedRepo() => FakeClinicRepository(clinic: approvedClinic)
  ..now = now0
  ..doctorList = [doctorA, doctorB];

Future<H> pumpOps(
  WidgetTester tester, {
  String initial = '/mitra/hari-ini',
  FakeClinicRepository? repo,
  Size size = const Size(800, 1800),
  double textScale = 1.0,
  ScannerBuilder? scanner,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = FakeAuthRepository()..snapshot = clinicSnapshot();
  final r = repo ?? approvedRepo();
  final session = Session(auth);
  final router = buildRouter(session, initialLocation: initial, clock: () => now0);
  addTearDown(router.dispose);
  addTearDown(session.dispose);
  final opened = <Uri>[];
  final scans = <ValueChanged<String>>[];
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<AuthRepository>.value(value: auth),
        Provider<CatalogRepository>.value(value: FakeCatalogRepository()),
        Provider<PatientRepository>.value(value: FakePatientRepository()),
        ChangeNotifierProvider<BookingDraft>.value(value: BookingDraft(store: MemoryDraftStore())),
        Provider<PdfSharer>.value(value: (bytes, name) async {}),
        Provider<ClinicRepository>.value(value: r),
        Provider<UrlOpener>.value(
          value: (u) async {
            opened.add(u);
            return true;
          },
        ),
        Provider<ScannerBuilder>.value(
          value:
              scanner ??
              (context, onCode) {
                scans.add(onCode);
                return const SizedBox(height: 60, child: Text('Kamera siap'));
              },
        ),
        ChangeNotifierProvider<Session>.value(value: session),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return H(router, r, opened, scans);
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(Key(key));
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Ketuk tombol yang sedang menahan dialog (indikator putarnya tidak pernah "selesai").
Future<void> tapBusy(WidgetTester tester, String key) async {
  final f = find.byKey(Key(key));
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> enter(WidgetTester tester, String key, String text) async {
  final f = find.byKey(Key(key));
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pump();
}

/// Menggulir daftar sampai [target] terlihat (bukan satu seretan), lalu mengetuknya.
Future<void> scrollTap(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 200, scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(target); // scrollUntilVisible berhenti saat baru sebagian terlihat
  await tester.pump();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  group('check-in dengan kode', () {
    testWidgets('kode huruf kecil dan berspasi dirapikan lalu diterima', (tester) async {
      final repo = approvedRepo()
        ..appts = [appt('a1')]
        ..bookingCodes = {'a1': 'ABCD2345'};
      await pumpOps(tester, initial: '/mitra/check-in', repo: repo);
      await enter(tester, 'code', '  abcd 2345 ');
      await tapKey(tester, 'submit');
      expect(repo.checkedInCodes, ['ABCD2345']);
      expect(find.byKey(const Key('done')), findsOneWidget);
      expect(repo.appts.single.status, 'checked_in');
      expect(find.byKey(const Key('error')), findsNothing);
    });

    testWidgets('kode salah menampilkan pesan, status janji tidak berubah', (tester) async {
      final repo = approvedRepo()
        ..appts = [appt('a1')]
        ..bookingCodes = {'a1': 'ABCD2345'};
      await pumpOps(tester, initial: '/mitra/check-in', repo: repo);
      await enter(tester, 'code', 'zzzz9999');
      await tapKey(tester, 'submit');
      expect(find.textContaining('tidak ditemukan'), findsOneWidget);
      expect(repo.appts.single.status, 'confirmed');
    });

    testWidgets('bukan hari ini: pesan dari server tampil', (tester) async {
      final repo = approvedRepo()
        ..appts = [appt('a1', at: now0.add(const Duration(days: 1)))]
        ..bookingCodes = {'a1': 'ABCD2345'};
      await pumpOps(tester, initial: '/mitra/check-in', repo: repo);
      await enter(tester, 'code', 'abcd2345');
      await tapKey(tester, 'submit');
      expect(find.text('Kode booking ini bukan untuk janji hari ini.'), findsOneWidget);
    });

    testWidgets('izin kamera ditolak: pesan tampil dan mengetik kode tetap berfungsi', (tester) async {
      final repo = approvedRepo()
        ..appts = [appt('a1')]
        ..bookingCodes = {'a1': 'ABCD2345'};
      await pumpOps(
        tester,
        initial: '/mitra/check-in',
        repo: repo,
        scanner: (context, onCode) => ScannerProblem(message: scannerErrorMessage(MobileScannerErrorCode.permissionDenied)),
      );
      expect(find.textContaining('Izin kamera ditolak'), findsOneWidget);
      expect(find.byKey(const Key('code')), findsOneWidget);
      await enter(tester, 'code', 'abcd 2345');
      await tapKey(tester, 'submit');
      expect(repo.appts.single.status, 'checked_in');
    });

    testWidgets('hasil pindai dirapikan sama seperti ketikan, dan dikirim sekali', (tester) async {
      final repo = approvedRepo()
        ..appts = [appt('a1')]
        ..bookingCodes = {'a1': 'ABCD2345'};
      final h = await pumpOps(tester, initial: '/mitra/check-in', repo: repo);
      h.scans.last('abcd-2345');
      h.scans.last('abcd-2345'); // pemindai bisa menembak berulang
      await tester.pumpAndSettle();
      expect(repo.calls.where((c) => c == 'checkIn'), hasLength(1));
      expect(repo.appts.single.status, 'checked_in');
      // Kode yang masih terlihat di kamera dipindai lagi sesudah berhasil: tidak ada galat yang menimpa sukses.
      h.scans.last('abcd-2345');
      await tester.pumpAndSettle();
      expect(repo.calls.where((c) => c == 'checkIn'), hasLength(1));
      expect(find.byKey(const Key('done')), findsOneWidget);
      expect(find.byKey(const Key('error')), findsNothing);
    });

    testWidgets('kolom kosong tidak memanggil server', (tester) async {
      final repo = approvedRepo();
      await pumpOps(tester, initial: '/mitra/check-in', repo: repo);
      await tapKey(tester, 'submit');
      expect(repo.calls.where((c) => c == 'checkIn'), isEmpty);
      expect(find.text('Isi kode booking dulu.'), findsOneWidget);
    });
  });

  group('pasien langsung', () {
    Future<void> fill(WidgetTester tester, {String? code}) async {
      await enter(tester, 'name', 'Budi Uji');
      await enter(tester, 'phone', '0812 3456 7890');
      await tapKey(tester, 'doctor');
      await tester.tap(find.text('dr. Andalas').last);
      await tester.pumpAndSettle();
      if (code != null) await enter(tester, 'patient_code', code);
    }

    testWidgets('tanpa kode pasien: masuk antrean', (tester) async {
      final repo = approvedRepo();
      await pumpOps(tester, initial: '/mitra/pasien-langsung', repo: repo);
      await fill(tester);
      await tapKey(tester, 'submit');
      expect(repo.walkIns.single, containsPair('phone', '081234567890'));
      expect(repo.appts.single.isWalkIn, isTrue);
      expect(find.byKey(const Key('done')), findsOneWidget);
    });

    testWidgets('kode pasien salah (server mengembalikan NULL) BUKAN keberhasilan', (tester) async {
      final repo = approvedRepo();
      await pumpOps(tester, initial: '/mitra/pasien-langsung', repo: repo);
      await fill(tester, code: 'salah123');
      await tapKey(tester, 'submit');
      expect(repo.walkIns, isEmpty);
      expect(repo.appts, isEmpty);
      expect(find.byKey(const Key('done')), findsNothing);
      expect(find.textContaining('Kode pasien salah'), findsOneWidget);
      // Isian tidak hilang, jadi bisa diperbaiki.
      expect(find.text('Budi Uji'), findsOneWidget);
    });

    testWidgets('kode pasien benar (huruf kecil, spasi) menautkan kunjungan', (tester) async {
      final repo = approvedRepo();
      await pumpOps(tester, initial: '/mitra/pasien-langsung', repo: repo);
      await fill(tester, code: ' pasien 12 ');
      await tapKey(tester, 'submit');
      expect(repo.walkIns.single['code'], 'PASIEN12');
      expect(find.textContaining('tertaut'), findsOneWidget);
    });

    testWidgets('terlalu banyak kode salah: pesan penguncian', (tester) async {
      final repo = approvedRepo()..wrongPatientCodeAttempts = 10;
      await pumpOps(tester, initial: '/mitra/pasien-langsung', repo: repo);
      await fill(tester, code: 'salah123');
      await tapKey(tester, 'submit');
      expect(find.textContaining('Terlalu banyak percobaan'), findsOneWidget);
    });

    testWidgets('nomor telepon tidak valid ditolak di formulir', (tester) async {
      final repo = approvedRepo();
      await pumpOps(tester, initial: '/mitra/pasien-langsung', repo: repo);
      await enter(tester, 'name', 'Budi Uji');
      await enter(tester, 'phone', 'abc');
      await tapKey(tester, 'submit');
      expect(repo.calls.where((c) => c.startsWith('addWalkIn')), isEmpty);
    });
  });

  group('hari ini', () {
    testWidgets('antrean dikelompokkan per dokter dengan status', (tester) async {
      final repo = approvedRepo()
        ..appts = [
          appt('a1', name: 'Pasien Satu', status: 'checked_in', queueNo: 1),
          appt('a2', name: 'Pasien Dua', status: 'in_progress', queueNo: 2),
          appt('a3', name: 'Pasien Tiga', doctor: 'd2', doctorName: 'dr. Barus'),
        ];
      await pumpOps(tester, repo: repo);
      expect(find.text('dr. Andalas'), findsOneWidget);
      expect(find.text('dr. Barus'), findsOneWidget);
      expect(find.text('Menunggu giliran'), findsOneWidget);
      expect(find.text('Sedang diperiksa'), findsOneWidget);
      expect(find.text('Terjadwal'), findsOneWidget);
    });

    testWidgets('tidak hadir: dikunci sebelum 30 menit, bisa sesudahnya', (tester) async {
      final repo = approvedRepo()
        ..appts = [
          appt('early', name: 'Belum Lama', at: now0.subtract(const Duration(minutes: 10))),
          appt('late', name: 'Sudah Lama', at: now0.subtract(const Duration(minutes: 31))),
        ];
      await pumpOps(tester, repo: repo);
      final early = tester.widget<TextButton>(find.byKey(const Key('noshow_early')));
      expect(early.onPressed, isNull);
      final late = tester.widget<TextButton>(find.byKey(const Key('noshow_late')));
      expect(late.onPressed, isNotNull);
      await tapKey(tester, 'noshow_late');
      await tapKey(tester, 'confirm_no_show');
      expect(repo.appts.firstWhere((a) => a.id == 'late').status, 'no_show');
      expect(repo.appts.firstWhere((a) => a.id == 'early').status, 'confirmed');
    });

    testWidgets('batalkan: alasan kurang dari 5 karakter ditolak, lalu berhasil', (tester) async {
      final repo = approvedRepo()..appts = [appt('a1')];
      await pumpOps(tester, repo: repo);
      await tapKey(tester, 'cancel_a1');
      await enter(tester, 'reason', 'abc');
      await tapKey(tester, 'reason_confirm');
      expect(find.text('Alasan minimal 5 karakter.'), findsOneWidget);
      expect(repo.calls.where((c) => c.startsWith('clinicCancel')), isEmpty);
      await enter(tester, 'reason', 'Dokter berhalangan');
      await tapKey(tester, 'reason_confirm');
      expect(repo.appts.single.status, 'cancelled');
      expect(repo.appts.single.cancelReason, 'Dokter berhalangan');
    });

    testWidgets('janji dibatalkan menampilkan telepon dan WhatsApp dari angka saja', (tester) async {
      final repo = approvedRepo()
        ..appts = [appt('a1', status: 'cancelled', cancelReason: 'Dokter cuti', phone: '0812-3456 7890')];
      final h = await pumpOps(tester, repo: repo);
      final contact = find.byKey(const Key('contact_a1'));
      expect(find.descendant(of: contact, matching: find.text('Telepon')), findsOneWidget);
      expect(find.descendant(of: contact, matching: find.text('WhatsApp')), findsOneWidget);
      await tester.tap(find.descendant(of: contact, matching: find.text('Telepon')));
      await tester.pump();
      await tester.tap(find.descendant(of: contact, matching: find.text('WhatsApp')));
      await tester.pump();
      expect(h.opened.map((u) => u.toString()), ['tel:081234567890', 'https://wa.me/6281234567890']);
    });

    testWidgets('janji aktif tidak menampilkan tombol kontak', (tester) async {
      final repo = approvedRepo()..appts = [appt('a1')];
      await pumpOps(tester, repo: repo);
      expect(find.text('WhatsApp'), findsNothing);
      expect(find.text('Telepon'), findsNothing);
    });

    testWidgets('tombol buka check-in dan pasien langsung', (tester) async {
      final h = await pumpOps(tester);
      // Halaman yang dibuka dengan push di dalam kerangka tab tidak mengubah alamat; periksa isi layarnya.
      await tapKey(tester, 'open_check_in');
      expect(find.text('Check-in pasien'), findsOneWidget);
      h.router.pop();
      await tester.pumpAndSettle();
      await tapKey(tester, 'open_walk_in');
      expect(find.text('Masukkan ke antrean'), findsOneWidget);
    });

    testWidgets('janji yang sudah check-in bisa ditagih', (tester) async {
      final repo = approvedRepo()..appts = [appt('a1', status: 'checked_in', queueNo: 1)];
      await pumpOps(tester, repo: repo);
      await tapKey(tester, 'invoice_a1');
      expect(find.text('Tagihan baru'), findsOneWidget);
      expect(find.byKey(const Key('line_name_0')), findsOneWidget);
    });
  });

  group('cuti', () {
    Future<void> fillForm(WidgetTester tester, {String from = '12-12-2026', String to = '14-12-2026'}) async {
      await tapKey(tester, 'doctor');
      await tester.tap(find.text('dr. Andalas').last);
      await tester.pumpAndSettle();
      await enter(tester, 'from', from);
      await enter(tester, 'to', to);
    }

    testWidgets('janji yang bentrok tampil SEBELUM konfirmasi dan tidak ada yang dibatalkan dulu', (tester) async {
      final repo = approvedRepo()
        ..appts = [
          appt('a1', name: 'Budi Bentrok', at: DateTime.utc(2026, 12, 12, 2)),
          appt('a2', name: 'Cici Aman', at: DateTime.utc(2026, 12, 20, 2)),
        ];
      await pumpOps(tester, initial: '/mitra/cuti/baru', repo: repo);
      await fillForm(tester);
      await tapKey(tester, 'check');
      expect(find.byKey(const Key('conflicts_title')), findsOneWidget);
      expect(find.text('1 janji bentrok dengan cuti ini'), findsOneWidget);
      expect(find.text('Budi Bentrok'), findsOneWidget);
      expect(find.text('Cici Aman'), findsNothing);
      expect(find.textContaining('09.00 WIB'), findsOneWidget); // 02.00 UTC = 09.00 WIB
      expect(repo.calls.where((c) => c.startsWith('addTimeOff')), isEmpty);
      expect(repo.appts.first.status, 'confirmed');

      await tapKey(tester, 'save_cancel');
      expect(repo.calls.last, 'addTimeOff:d1:2026-12-12:2026-12-14:cancel=true');
      expect(repo.appts.firstWhere((a) => a.id == 'a1').status, 'cancelled');
      expect(repo.appts.firstWhere((a) => a.id == 'a1').cancelReason, 'Dokter cuti');
      expect(repo.appts.firstWhere((a) => a.id == 'a2').status, 'confirmed');
    });

    testWidgets('tanpa janji bentrok: simpan langsung tanpa membatalkan', (tester) async {
      final repo = approvedRepo();
      await pumpOps(tester, initial: '/mitra/cuti/baru', repo: repo);
      await fillForm(tester);
      await tapKey(tester, 'check');
      expect(find.byKey(const Key('no_conflicts')), findsOneWidget);
      await tapKey(tester, 'save');
      expect(repo.calls.last, 'addTimeOff:d1:2026-12-12:2026-12-14:cancel=false');
      expect(repo.timeOff, hasLength(1));
    });

    testWidgets('mengubah tanggal sesudah pemeriksaan membatalkan hasil pemeriksaan', (tester) async {
      final repo = approvedRepo();
      await pumpOps(tester, initial: '/mitra/cuti/baru', repo: repo);
      await fillForm(tester);
      await tapKey(tester, 'check');
      expect(find.byKey(const Key('save')), findsOneWidget);
      await enter(tester, 'to', '15-12-2026');
      expect(find.byKey(const Key('save')), findsNothing);
      expect(find.byKey(const Key('check')), findsOneWidget);
    });

    testWidgets('tanggal sebelum hari ini ditolak di layar', (tester) async {
      final repo = approvedRepo();
      await pumpOps(tester, initial: '/mitra/cuti/baru', repo: repo);
      await fillForm(tester, from: '01-12-2026', to: '02-12-2026');
      await tapKey(tester, 'check');
      expect(find.text('Cuti tidak bisa dimulai sebelum hari ini.'), findsOneWidget);
      expect(repo.calls.where((c) => c.startsWith('timeOffConflicts')), isEmpty);
    });

    testWidgets('janji baru muncul sesudah pemeriksaan (has_conflicts): daftar diperbarui, tidak membatalkan diam-diam', (
      tester,
    ) async {
      final repo = approvedRepo();
      await pumpOps(tester, initial: '/mitra/cuti/baru', repo: repo);
      await fillForm(tester);
      await tapKey(tester, 'check');
      expect(find.byKey(const Key('no_conflicts')), findsOneWidget);
      // Pasien lain memesan saat klinik masih membaca.
      repo.appts = [appt('new', name: 'Dewi Baru', at: DateTime.utc(2026, 12, 13, 2))];
      await tapKey(tester, 'save');
      expect(find.text('Ada janji pada tanggal cuti. Periksa daftarnya lalu konfirmasi pembatalan.'), findsOneWidget);
      expect(find.text('Dewi Baru'), findsOneWidget);
      expect(repo.appts.single.status, 'confirmed');
      expect(repo.timeOff, isEmpty);
    });

    testWidgets('daftar cuti menampilkan cuti yang akan datang', (tester) async {
      final repo = approvedRepo();
      repo.timeOff.add(
        TimeOffEntry(
          id: 'o1',
          doctorId: 'd1',
          doctorName: 'dr. Andalas',
          from: DateTime.utc(2026, 12, 20),
          to: DateTime.utc(2026, 12, 22),
          note: 'Seminar',
        ),
      );
      await pumpOps(tester, initial: '/mitra/cuti', repo: repo);
      expect(find.text('dr. Andalas'), findsOneWidget);
      expect(find.text('20 Desember 2026 sampai 22 Desember 2026'), findsOneWidget);
      expect(find.text('Seminar'), findsOneWidget);
    });
  });

  group('layanan', () {
    testWidgets('tambah, nama kembar ditolak, nonaktifkan', (tester) async {
      final repo = approvedRepo();
      await pumpOps(tester, initial: '/mitra/layanan', repo: repo);
      await tapKey(tester, 'add_service');
      await enter(tester, 'service_name', 'Cabut gigi');
      await enter(tester, 'service_price', '150.000');
      await tapKey(tester, 'save_service');
      expect(repo.serviceList.single.price, 150000);
      expect(find.text('Cabut gigi'), findsOneWidget);

      await tapKey(tester, 'add_service');
      await enter(tester, 'service_name', ' CABUT GIGI ');
      await enter(tester, 'service_price', '1000');
      await tapKey(tester, 'save_service');
      expect(find.textContaining('Sudah ada layanan dengan nama itu'), findsOneWidget);
      expect(repo.serviceList, hasLength(1));
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      await tapKey(tester, 'active_s1');
      expect(repo.serviceList.single.active, isFalse);
    });

    testWidgets('harga terlalu besar ditolak di formulir', (tester) async {
      final repo = approvedRepo();
      await pumpOps(tester, initial: '/mitra/layanan', repo: repo);
      await tapKey(tester, 'add_service');
      await enter(tester, 'service_name', 'Operasi');
      await enter(tester, 'service_price', '100000001');
      await tapKey(tester, 'save_service');
      expect(repo.calls.where((c) => c.startsWith('saveService')), isEmpty);
    });
  });

  group('tagihan', () {
    testWidgets('formulir terisi dari tarif dokter dan layanan; total pratinjau; server membuat tagihan', (tester) async {
      final repo = approvedRepo()
        ..appts = [appt('a1', status: 'checked_in', queueNo: 1)]
        ..serviceList = [
          const ServiceItem(id: 's1', name: 'Cek gula darah', price: 25000),
          const ServiceItem(id: 's2', name: 'Layanan lama', price: 1000, active: false),
        ];
      final h = await pumpOps(tester, initial: '/mitra/tagihan/baru?janji=a1', repo: repo);
      expect(find.text('Siti Uji'), findsWidgets);
      expect(tester.widget<TextField>(find.byKey(const Key('line_name_0'))).controller!.text, 'Konsultasi dr. Andalas');
      expect(tester.widget<TextField>(find.byKey(const Key('line_price_0'))).controller!.text, '150000');
      expect(find.text('Layanan lama · Rp 1.000'), findsNothing); // nonaktif tidak ditawarkan
      expect(find.text('Perkiraan total: Rp 150.000'), findsOneWidget);

      await tapKey(tester, 'service_s1');
      expect(find.text('Perkiraan total: Rp 175.000'), findsOneWidget);
      await tapKey(tester, 'add_line');
      await enter(tester, 'line_name_2', 'Obat batuk');
      await enter(tester, 'line_price_2', '20000');
      await enter(tester, 'line_qty_2', '2');
      expect(find.text('Perkiraan total: Rp 215.000'), findsOneWidget);

      await tapKey(tester, 'submit');
      final inv = repo.invoiceList.single;
      expect(inv.total, 215000);
      expect(inv.items.map((i) => i.name), ['Konsultasi dr. Andalas', 'Cek gula darah', 'Obat batuk']);
      expect(loc(h.router), '/mitra/tagihan/inv-1');
      expect(find.text('INV-20261211-001'), findsOneWidget);
    });

    testWidgets('baris tidak valid tidak dikirim', (tester) async {
      final repo = approvedRepo()..appts = [appt('a1', status: 'checked_in', queueNo: 1)];
      await pumpOps(tester, initial: '/mitra/tagihan/baru?janji=a1', repo: repo);
      await enter(tester, 'line_price_0', '12abc');
      await tapKey(tester, 'submit');
      expect(find.text('Harga harus 0 sampai 100.000.000.'), findsOneWidget);
      expect(repo.invoiceList, isEmpty);
    });

    testWidgets('dokter tanpa tarif: tidak ada baris awal; baris sendiri tetap bisa', (tester) async {
      final repo = approvedRepo()..appts = [appt('a1', doctor: 'd2', doctorName: 'dr. Barus', status: 'completed')];
      await pumpOps(tester, initial: '/mitra/tagihan/baru?janji=a1', repo: repo);
      expect(find.byKey(const Key('line_name_0')), findsNothing);
      await tapKey(tester, 'add_line');
      await enter(tester, 'line_name_0', 'Konsultasi');
      await enter(tester, 'line_price_0', '50000');
      await tapKey(tester, 'submit');
      expect(repo.invoiceList.single.total, 50000);
    });

    testWidgets('ketukan ganda pada Buat tagihan hanya membuat satu tagihan', (tester) async {
      final gate = Completer<void>();
      final repo = approvedRepo()
        ..appts = [appt('a1', status: 'checked_in', queueNo: 1)]
        ..beforeAction = () => gate.future;
      await pumpOps(tester, initial: '/mitra/tagihan/baru?janji=a1', repo: repo);
      final f = find.byKey(const Key('submit'));
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pump();
      await tester.tap(f, warnIfMissed: false);
      await tester.pump();
      gate.complete();
      await tester.pumpAndSettle();
      expect(repo.calls.where((c) => c.startsWith('createInvoice')), hasLength(1));
      expect(repo.invoiceList, hasLength(1));
    });

    testWidgets('janji tanpa tagihan aktif muncul di pilihan; yang belum bisa ditagih tidak', (tester) async {
      final repo = approvedRepo()
        ..appts = [
          appt('a1', name: 'Belum Ditagih', status: 'completed'),
          appt('a2', name: 'Sudah Ditagih', doctor: 'd2', doctorName: 'dr. Barus', status: 'completed'),
          appt('a3', name: 'Masih Terjadwal'),
        ];
      await pumpOps(tester, initial: '/mitra/tagihan/baru', repo: repo);
      expect(find.text('Belum Ditagih'), findsOneWidget);
      expect(find.text('Masih Terjadwal'), findsNothing);
      await tapKey(tester, 'candidate_a2');
      await tapKey(tester, 'submit'); // tanpa baris: ditolak
      expect(find.text('Tambahkan minimal satu baris.'), findsOneWidget);
    });

    Future<FakeClinicRepository> unpaid(WidgetTester tester) async {
      final repo = approvedRepo()..appts = [appt('a1', status: 'checked_in', queueNo: 1)];
      await pumpOps(tester, initial: '/mitra/tagihan/baru?janji=a1', repo: repo);
      await tapKey(tester, 'submit');
      return repo;
    }

    testWidgets('catat pembayaran dengan metode; tagihan lunas tidak bisa dibayar lagi', (tester) async {
      final repo = await unpaid(tester);
      await tapKey(tester, 'pay');
      await tapKey(tester, 'pay_confirm');
      expect(find.text('Pilih metode pembayaran.'), findsOneWidget);
      await tapKey(tester, 'method_qris');
      await tapKey(tester, 'pay_confirm');
      expect(repo.invoiceList.single.status, 'paid');
      expect(repo.invoiceList.single.method, 'qris');
      expect(find.textContaining('Dibayar dengan QRIS'), findsOneWidget);
      expect(find.byKey(const Key('pay')), findsNothing);
    });

    testWidgets('batalkan tagihan: alasan minimal 5 karakter, lalu janji bisa ditagih ulang', (tester) async {
      final repo = await unpaid(tester);
      await tapKey(tester, 'void');
      await enter(tester, 'reason', 'abcd');
      await tapKey(tester, 'reason_confirm');
      expect(find.text('Alasan minimal 5 karakter.'), findsOneWidget);
      await enter(tester, 'reason', 'Salah input harga');
      await tapKey(tester, 'reason_confirm');
      expect(repo.invoiceList.single.status, 'void');
      expect(find.text('Salah input harga'), findsOneWidget);
      expect(find.byKey(const Key('void')), findsNothing);
      expect((await repo.invoiceCandidates('c1', now: now0)).map((a) => a.id), ['a1']);
    });

    testWidgets('daftar tagihan memuat status dan total', (tester) async {
      final repo = await unpaid(tester);
      await pumpOps(tester, initial: '/mitra/tagihan', repo: repo);
      expect(find.text('INV-20261211-001'), findsOneWidget);
      expect(find.text('Belum lunas'), findsOneWidget);
      expect(find.textContaining('Rp 150.000'), findsOneWidget);
    });
  });

  group('klinik belum disetujui', () {
    testWidgets('fitur operasional tertutup dan tidak ada navigasi klinik', (tester) async {
      final repo = FakeClinicRepository(
        clinic: const OwnClinic(id: 'c1', status: ClinicStatus.submitted, name: 'Klinik Uji'),
      );
      for (final path in [
        '/mitra/hari-ini',
        '/mitra/kalender',
        '/mitra/tagihan',
        '/mitra/check-in',
        '/mitra/pasien-langsung',
        '/mitra/cuti',
        '/mitra/layanan',
      ]) {
        await pumpOps(tester, initial: path, repo: repo);
        expect(find.textContaining('tersedia setelah klinik disetujui'), findsOneWidget, reason: path);
        expect(find.byType(FloatingNavBar), findsNothing, reason: path);
        expect(find.byKey(const Key('open_check_in')), findsNothing, reason: path);
      }
      expect(repo.calls.where((c) => c.startsWith('appointmentsOn') || c.startsWith('checkIn')), isEmpty);
    });

    testWidgets('status klinik yang belum disetujui tidak menawarkan operasional', (tester) async {
      final repo = FakeClinicRepository(
        clinic: const OwnClinic(id: 'c1', status: ClinicStatus.submitted, name: 'Klinik Uji'),
      );
      await pumpOps(tester, initial: '/mitra/status', repo: repo);
      expect(find.byKey(const Key('operations')), findsNothing);
    });

    testWidgets('status klinik yang disetujui menawarkan operasional', (tester) async {
      final h = await pumpOps(tester, initial: '/mitra/status');
      await tapKey(tester, 'operations');
      expect(loc(h.router), '/mitra/hari-ini');
    });
  });

  group('navigasi klinik', () {
    testWidgets('klinik disetujui: lima tab dan Lainnya memuat semua fitur', (tester) async {
      final h = await pumpOps(tester);
      for (final label in ['Hari ini', 'Kalender', 'Dokter', 'Tagihan', 'Lainnya']) {
        expect(find.byTooltip(label), findsOneWidget);
      }
      await tester.tap(find.byTooltip('Kalender'));
      await tester.pumpAndSettle();
      expect(loc(h.router), '/mitra/kalender');
      await tester.tap(find.byTooltip('Lainnya'));
      await tester.pumpAndSettle();
      for (final k in ['more_check_in', 'more_walk_in', 'more_time_off', 'more_services', 'more_status', 'more_profile']) {
        expect(find.byKey(Key(k)), findsOneWidget, reason: k);
      }
      await tapKey(tester, 'more_services');
      expect(find.text('Layanan dan tarif'), findsOneWidget);
      // Halaman di bawah Lainnya tetap menyorot tab Lainnya.
      final handle = tester.ensureSemantics();
      final nav = find.byType(FloatingNavBar);
      expect(
        tester.getSemantics(find.descendant(of: nav, matching: find.bySemanticsLabel('Lainnya'))),
        containsSemantics(label: 'Lainnya', isButton: true, isSelected: true),
      );
      expect(
        tester.getSemantics(find.descendant(of: nav, matching: find.bySemanticsLabel('Kalender'))),
        isNot(containsSemantics(isSelected: true)),
      );
      handle.dispose();
    });

    testWidgets('kalender menampilkan janji per hari dan pindah hari', (tester) async {
      final repo = approvedRepo()
        ..appts = [
          appt('a1', name: 'Hari Ini Saja'),
          appt('a2', name: 'Besok Saja', at: now0.add(const Duration(days: 1))),
        ];
      await pumpOps(tester, initial: '/mitra/kalender', repo: repo);
      expect(find.text('Hari Ini Saja'), findsOneWidget);
      expect(find.text('Besok Saja'), findsNothing);
      await tapKey(tester, 'next_day');
      expect(find.text('Besok Saja'), findsOneWidget);
      expect(find.text('Hari Ini Saja'), findsNothing);
      expect(find.text('12 Desember 2026'), findsOneWidget);
    });

    testWidgets('kalender: tanggal diambil menurut WIB (23.30 WIB masih hari itu)', (tester) async {
      // 11 Desember 23.30 WIB = 11 Desember 16.30 UTC. Hari WIB 12 dimulai 11 Desember 17.00 UTC.
      final repo = approvedRepo()..appts = [appt('late', name: 'Malam Hari', at: DateTime.utc(2026, 12, 11, 16, 30))];
      await pumpOps(tester, initial: '/mitra/kalender', repo: repo);
      expect(find.text('Malam Hari'), findsOneWidget);
      expect(find.textContaining('23.30'), findsOneWidget);
    });
  });

  group('privasi: tanpa keluhan, diagnosis, atau resep', () {
    testWidgets('layar operasional tidak memuat teks keluhan, diagnosis, atau resep', (tester) async {
      final repo = approvedRepo()
        ..appts = [
          appt('a1', status: 'checked_in', queueNo: 1),
          appt('a2', status: 'cancelled', cancelReason: 'Dokter cuti'),
          appt('a3', status: 'completed'),
        ]
        ..serviceList = [const ServiceItem(id: 's1', name: 'Cabut gigi', price: 1000)];
      for (final path in [
        '/mitra/hari-ini',
        '/mitra/kalender',
        '/mitra/tagihan',
        '/mitra/tagihan/baru',
        '/mitra/tagihan/baru?janji=a1',
        '/mitra/check-in',
        '/mitra/pasien-langsung',
        '/mitra/cuti',
        '/mitra/cuti/baru',
        '/mitra/layanan',
        '/mitra/lainnya',
      ]) {
        await pumpOps(tester, initial: path, repo: repo);
        for (final word in ['keluhan', 'diagnosis', 'resep', 'alergi', 'complaint']) {
          expect(find.textContaining(RegExp(word, caseSensitive: false)), findsNothing, reason: '$path memuat "$word"');
        }
      }
    });

    test('repositori klinik tidak pernah menyebut tabel atau kolom rahasia klinis', () {
      final src = File('lib/data/clinic_repository.dart').readAsStringSync();
      for (final banned in [
        'appointment_notes',
        'complaint',
        'health_profiles',
        'medical_records',
        'record_addenda',
        'prescription',
        'assessment',
        'allergies',
      ]) {
        expect(src, isNot(contains(banned)), reason: banned);
      }
      // Tidak pernah select(*) (clinics, doctors, profiles, maupun tabel lain).
      expect(RegExp(r'''select\(\s*['"]\*['"]\s*\)''').hasMatch(src), isFalse);
      expect(src, isNot(contains('select()')));
    });

    test('model janji klinik tidak punya bidang keluhan', () {
      final src = File('lib/models/clinic_ops.dart').readAsStringSync().toLowerCase();
      expect(src, isNot(contains('complaint')));
      expect(src, isNot(contains('keluhan')));
    });
  });

  group('tata letak 360px dan teks 2x', () {
    const narrow = Size(360, 740);

    void noOverflow(WidgetTester tester) => expect(tester.takeException(), isNull);

    Future<void> scrollTo(WidgetTester tester, String key) =>
        tester.scrollUntilVisible(find.byKey(Key(key)), 200, scrollable: find.byType(Scrollable).first);

    testWidgets('hari ini', (tester) async {
      final repo = approvedRepo()
        ..appts = [
          appt(
            'a1',
            name: 'Nama Pasien Yang Sangat Panjang Sekali Untuk Menguji Tata Letak',
            status: 'cancelled',
            cancelReason: 'Dokter cuti',
          ),
          appt('a2', status: 'confirmed', at: now0.subtract(const Duration(hours: 1))),
          appt('a3', status: 'checked_in', queueNo: 1),
        ];
      await pumpOps(tester, repo: repo, size: narrow, textScale: 2.0);
      noOverflow(tester);
      for (final k in ['open_check_in', 'open_walk_in', 'reload']) {
        expect(tester.getSize(find.byKey(Key(k))).height, greaterThanOrEqualTo(48), reason: k);
      }
      await scrollTo(tester, 'invoice_a3');
      await scrollTo(tester, 'cancel_a3');
      for (final k in ['cancel_a3', 'invoice_a3']) {
        expect(tester.getSize(find.byKey(Key(k))).height, greaterThanOrEqualTo(48), reason: k);
      }
      noOverflow(tester);
    });

    testWidgets('check-in', (tester) async {
      await pumpOps(tester, initial: '/mitra/check-in', size: narrow, textScale: 2.0);
      await scrollTo(tester, 'submit');
      noOverflow(tester);
    });

    testWidgets('pasien langsung', (tester) async {
      await pumpOps(tester, initial: '/mitra/pasien-langsung', size: narrow, textScale: 2.0);
      await scrollTo(tester, 'submit');
      noOverflow(tester);
    });

    testWidgets('cuti: formulir sampai konfirmasi dengan janji bentrok', (tester) async {
      final repo = approvedRepo()
        ..appts = [appt('a1', name: 'Budi Bentrok Panjang Sekali Namanya', at: DateTime.utc(2026, 12, 12, 2))];
      await pumpOps(tester, initial: '/mitra/cuti/baru', repo: repo, size: narrow, textScale: 2.0);
      await scrollTap(tester, find.byKey(const Key('doctor')));
      await tester.tap(find.text('dr. Andalas').last);
      await tester.pumpAndSettle();
      await scrollTo(tester, 'from');
      await tester.enterText(find.byKey(const Key('from')), '12-12-2026');
      await scrollTo(tester, 'to');
      await tester.enterText(find.byKey(const Key('to')), '14-12-2026');
      await scrollTap(tester, find.byKey(const Key('check')));
      await scrollTo(tester, 'save_cancel');
      noOverflow(tester);
    });

    testWidgets('layanan dan dialognya', (tester) async {
      final repo = approvedRepo()
        ..serviceList = [const ServiceItem(id: 's1', name: 'Layanan dengan nama yang cukup panjang', price: 25000)];
      await pumpOps(tester, initial: '/mitra/layanan', repo: repo, size: narrow, textScale: 2.0);
      await scrollTo(tester, 'edit_s1');
      await tapKey(tester, 'add_service');
      noOverflow(tester);
      expect(find.byKey(const Key('save_service')), findsOneWidget);
    });

    testWidgets('formulir tagihan', (tester) async {
      final repo = approvedRepo()
        ..appts = [appt('a1', status: 'checked_in', queueNo: 1)]
        ..serviceList = [for (var i = 0; i < 4; i++) ServiceItem(id: 's$i', name: 'Layanan nomor $i', price: 1000 * (i + 1))];
      await pumpOps(tester, initial: '/mitra/tagihan/baru?janji=a1', repo: repo, size: narrow, textScale: 2.0);
      await scrollTo(tester, 'add_line');
      await scrollTo(tester, 'submit');
      noOverflow(tester);
    });

    testWidgets('rincian tagihan dan dialog pembayaran', (tester) async {
      final repo = approvedRepo()..appts = [appt('a1', status: 'checked_in', queueNo: 1)];
      await pumpOps(tester, initial: '/mitra/tagihan/baru?janji=a1', repo: repo, size: narrow, textScale: 2.0);
      await scrollTap(tester, find.byKey(const Key('submit')));
      await scrollTap(tester, find.byKey(const Key('pay')));
      noOverflow(tester);
      expect(find.byKey(const Key('pay_confirm')), findsOneWidget);
    });

    testWidgets('lainnya dan kalender', (tester) async {
      await pumpOps(tester, initial: '/mitra/lainnya', size: narrow, textScale: 2.0);
      await scrollTo(tester, 'more_sign_out');
      noOverflow(tester);
      await pumpOps(tester, initial: '/mitra/kalender', size: narrow, textScale: 2.0);
      noOverflow(tester);
    });
  });

  group('dokter: verifikasi ulang', () {
    testWidgets('dokter pending yang masih punya janji ditandai Menunggu verifikasi ulang', (tester) async {
      final repo = approvedRepo()
        ..doctorList = [
          const StaffDoctor(id: 'd1', name: 'dr. Andalas', specialtyId: 1, specialty: 'Umum', status: DoctorStatus.pending),
          const StaffDoctor(id: 'd2', name: 'dr. Baru', specialtyId: 1, specialty: 'Umum', status: DoctorStatus.pending),
        ]
        ..appts = [appt('a1')];
      await pumpOps(tester, initial: '/mitra/dokter', repo: repo);
      expect(find.text('Menunggu verifikasi ulang'), findsOneWidget);
      expect(find.byKey(const Key('recheck_note')), findsOneWidget);
      expect(find.textContaining('tidak dapat memanggil antrean sampai diverifikasi ulang'), findsOneWidget);
      expect(find.textContaining('tidak bisa dilayani'), findsNothing);
      expect(find.text('Menunggu pemeriksaan admin'), findsOneWidget); // dr. Baru: pendaftaran baru
    });

    testWidgets('mengubah nama dokter approved yang punya janji: dialog peringatan, Batal tidak menyimpan', (tester) async {
      final repo = approvedRepo()..appts = [appt('a1')];
      await pumpOps(tester, initial: '/mitra/dokter/d1', repo: repo);
      await enter(tester, 'doctor_name', 'dr. Andalas Baru');
      await tapBusy(tester, 'save_doctor');
      expect(find.text('Dokter perlu diverifikasi ulang'), findsOneWidget);
      expect(find.textContaining('tidak dapat memanggil antrean sampai diverifikasi ulang'), findsOneWidget);
      await tapKey(tester, 'recheck_cancel');
      expect(repo.calls.where((c) => c.startsWith('updateDoctor')), isEmpty);
      await tapBusy(tester, 'save_doctor');
      await tapKey(tester, 'recheck_confirm');
      expect(repo.calls.where((c) => c.startsWith('updateDoctor')), hasLength(1));
    });

    testWidgets('mengubah SIP juga memicu peringatan', (tester) async {
      final repo = approvedRepo()..appts = [appt('a1')];
      await pumpOps(tester, initial: '/mitra/dokter/d1', repo: repo);
      await enter(tester, 'doctor_sip', 'UJI/SIP/BARU');
      await tapBusy(tester, 'save_doctor');
      expect(find.text('Dokter perlu diverifikasi ulang'), findsOneWidget);
    });

    testWidgets('ubah tarif saja tidak memicu peringatan; tanpa janji mendatang juga tidak', (tester) async {
      final repo = approvedRepo()..appts = [appt('a1')];
      await pumpOps(tester, initial: '/mitra/dokter/d1', repo: repo);
      await enter(tester, 'doctor_fee', '175000');
      await tapKey(tester, 'save_doctor');
      expect(find.text('Dokter perlu diverifikasi ulang'), findsNothing);
      expect(repo.calls.where((c) => c.startsWith('updateDoctor')), hasLength(1));

      final repo2 = approvedRepo();
      await pumpOps(tester, initial: '/mitra/dokter/d1', repo: repo2);
      await enter(tester, 'doctor_name', 'dr. Andalas Baru');
      await tapKey(tester, 'save_doctor');
      expect(find.text('Dokter perlu diverifikasi ulang'), findsNothing);
      expect(repo2.calls.where((c) => c.startsWith('updateDoctor')), hasLength(1));
    });

    testWidgets('mengganti spesialisasi juga memicu peringatan', (tester) async {
      final repo = approvedRepo()..appts = [appt('a1')];
      await pumpOps(tester, initial: '/mitra/dokter/d1', repo: repo);
      await tapKey(tester, 'doctor_specialty');
      await tester.tap(find.text('Anak').last);
      await tester.pumpAndSettle();
      await tapBusy(tester, 'save_doctor');
      expect(find.text('Dokter perlu diverifikasi ulang'), findsOneWidget);
    });
  });

  group('dokter: formulir baru', () {
    testWidgets('durasi per pasien bawaan 30 menit', (tester) async {
      await pumpOps(tester, initial: '/mitra/dokter/baru');
      final slot = tester.widget<TextFormField>(find.byKey(const Key('doctor_slot')));
      expect(slot.controller!.text, '30');
    });
  });

  group('CRUD klinik dari layar', () {
    testWidgets('tambah dokter mengirim isian lengkap lewat add_doctor', (tester) async {
      final repo = approvedRepo();
      await pumpOps(tester, initial: '/mitra/dokter', repo: repo);
      await tapKey(tester, 'add_doctor');
      await enter(tester, 'doctor_name', 'dr. Cahaya');
      await tapKey(tester, 'doctor_specialty');
      await tester.tap(find.text('Umum').last);
      await tester.pumpAndSettle();
      await enter(tester, 'doctor_fee', '120000');
      await enter(tester, 'doctor_email', 'cahaya@uji.test');
      await enter(tester, 'doctor_sip', 'UJI/SIP/9');
      await enter(tester, 'doctor_sip_expires_on', '31-12-2027');
      await tapKey(tester, 'save_doctor');
      expect(repo.calls, contains('addDoctor:dr. Cahaya'));
    });

    testWidgets('nonaktifkan lalu aktifkan kembali dokter', (tester) async {
      final repo = approvedRepo()
        ..doctorList = [
          doctorA,
          const StaffDoctor(
            id: 'd9',
            name: 'dr. Cuti Panjang',
            specialtyId: 1,
            specialty: 'Umum',
            status: DoctorStatus.inactive,
          ),
        ];
      await pumpOps(tester, initial: '/mitra/dokter', repo: repo);
      expect(find.byKey(const Key('activate_d1')), findsNothing);
      expect(find.byKey(const Key('deactivate_d9')), findsNothing);
      await tapKey(tester, 'deactivate_d1');
      expect(repo.calls, contains('setDoctorActive:d1:false'));
      await tapKey(tester, 'activate_d9');
      expect(repo.calls, contains('setDoctorActive:d9:true'));
    });

    testWidgets('layar jadwal praktik menyimpan jadwal dokter yang dipilih', (tester) async {
      final repo = approvedRepo();
      await pumpOps(tester, initial: '/mitra/dokter/d1/jadwal', repo: repo);
      await tapKey(tester, 'add_1');
      await tapKey(tester, 'save_hours');
      expect(repo.calls, contains('saveDoctorSessions:d1'));
      expect(repo.sessions[1]!.single.start, '08:00');
    });

    testWidgets('ubah nama dan harga layanan yang sudah ada', (tester) async {
      final repo = approvedRepo();
      await pumpOps(tester, initial: '/mitra/layanan', repo: repo);
      await tapKey(tester, 'add_service');
      await enter(tester, 'service_name', 'Cabut gigi');
      await enter(tester, 'service_price', '150000');
      await tapKey(tester, 'save_service');
      await tapKey(tester, 'edit_s1');
      await enter(tester, 'service_name', 'Cabut gigi susu');
      await enter(tester, 'service_price', '90000');
      await tapKey(tester, 'save_service');
      expect(repo.serviceList.single.name, 'Cabut gigi susu');
      expect(repo.serviceList.single.price, 90000);
    });
  });
}
