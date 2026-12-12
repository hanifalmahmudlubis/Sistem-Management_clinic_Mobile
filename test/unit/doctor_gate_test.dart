import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/data/doctor_repository.dart';
import 'package:klinikku/models/account.dart';
import 'package:klinikku/models/doctor_work.dart';
import 'package:klinikku/models/record.dart';
import 'package:klinikku/router.dart';
import 'package:klinikku/state/session.dart';

void main() {
  final paths = [
    '/dokter',
    '/dokter/arsip',
    '/dokter/arsip/r1',
    '/dokter/jadwal',
    '/dokter/akun',
    '/dokter/pasien/a1',
    '/dokter/rekam/a1',
  ];

  group('gerbang /dokter: tahap sesi x peran', () {
    test('hanya dokter pada sesi kuat (ready) yang lolos', () {
      for (final p in paths) {
        expect(resolveRedirect(SessionStage.ready, Uri.parse(p), role: Role.doctor), isNull, reason: p);
      }
    });

    test('setiap peran lain pada sesi ready diarahkan ke /', () {
      for (final role in [Role.user, Role.clinic, Role.admin, null]) {
        for (final p in paths) {
          expect(resolveRedirect(SessionStage.ready, Uri.parse(p), role: role), '/', reason: '$role $p');
        }
      }
    });

    test('tamu diarahkan ke /', () {
      for (final p in paths) {
        expect(resolveRedirect(SessionStage.guest, Uri.parse(p)), '/', reason: p);
      }
    });

    test('setiap peran x tahap yang belum kuat tidak lolos', () {
      for (final role in [Role.user, Role.clinic, Role.doctor, Role.admin, null]) {
        for (final stage in [SessionStage.needsProfile, SessionStage.needsMfaEnroll, SessionStage.needsMfaCode]) {
          for (final p in paths) {
            expect(resolveRedirect(stage, Uri.parse(p), role: role), '/', reason: '$stage $role $p');
          }
        }
        expect(resolveRedirect(SessionStage.needsPasswordSignIn, Uri.parse('/dokter'), role: role), '/mitra/masuk');
      }
    });

    test('saat memuat tidak ada keputusan; setelah siap, dokter kembali ke tujuannya', () {
      expect(
        resolveRedirect(SessionStage.loading, Uri.parse('/dokter/arsip'), role: null),
        '/memuat?next=%2Fdokter%2Farsip',
      );
      expect(resolveRedirect(SessionStage.loadFailed, Uri.parse('/dokter'), role: null), startsWith('/gagal-muat'));
      expect(
        resolveRedirect(SessionStage.ready, Uri.parse('/memuat?next=%2Fdokter%2Farsip'), role: Role.doctor),
        '/dokter/arsip',
      );
    });

    test('variasi penulisan jalur (huruf besar, garis miring akhir, query) tetap digerbang', () {
      expect(resolveRedirect(SessionStage.ready, Uri.parse('/dokter/'), role: Role.user), '/');
      expect(resolveRedirect(SessionStage.ready, Uri.parse('/dokter?x=1'), role: Role.clinic), '/');
      expect(resolveRedirect(SessionStage.ready, Uri.parse('/Dokter'), role: Role.admin), '/');
      expect(resolveRedirect(SessionStage.ready, Uri.parse('/DOKTER/ARSIP'), role: Role.user), '/');
      expect(resolveRedirect(SessionStage.guest, Uri.parse('/DoKtEr/rekam/a1'), role: null), '/');
      expect(resolveRedirect(SessionStage.ready, Uri.parse('/DOKTER/arsip'), role: Role.doctor), isNull);
    });

    test('jalur mitra/dokter (milik klinik) dan admin tidak terpengaruh', () {
      expect(resolveRedirect(SessionStage.ready, Uri.parse('/mitra/dokter'), role: Role.clinic), isNull);
      expect(resolveRedirect(SessionStage.ready, Uri.parse('/admin'), role: Role.doctor), '/');
      expect(resolveRedirect(SessionStage.ready, Uri.parse('/dokterxyz'), role: Role.user), isNot('/'));
    });
  });

  group('muatan rekam medis', () {
    test('kunci persis seperti server; isian kosong dibuang; baris resep tanpa nama diabaikan', () {
      const d = RecordDraft(
        subjective: '  Batuk  ',
        objective: '   ',
        assessment: ' ISPA ',
        plan: '',
        patientNote: 'Minum air',
        prescriptions: [
          PrescriptionLine(name: ' Parasetamol ', dose: '3 x 1', instructions: ''),
          PrescriptionLine(name: '   ', dose: 'x', instructions: 'y'),
        ],
      );
      expect(d.toPayload(), {
        'subjective': 'Batuk',
        'assessment': 'ISPA',
        'patient_note': 'Minum air',
        'prescriptions': [
          {'name': 'Parasetamol', 'dose': '3 x 1'},
        ],
      });
      const allowed = {'subjective', 'objective', 'assessment', 'plan', 'patient_note', 'prescriptions'};
      expect(d.toPayload().keys.toSet().difference(allowed), isEmpty);
    });

    test('umur dihitung penuh menurut tanggal WIB', () {
      final now = DateTime.utc(2026, 12, 11, 3);
      expect(ageYears(DateTime.utc(1990, 12, 11), now), 36);
      expect(ageYears(DateTime.utc(1990, 12, 12), now), 35);
      expect(ageYears(null, now), isNull);
      // 11 Des 2026 23.00 UTC = 12 Des 06.00 WIB.
      expect(ageYears(DateTime.utc(1990, 12, 12), DateTime.utc(2026, 12, 11, 23)), 36);
    });

    test('jendela data pasien: terbuka sampai 24 jam sesudah selesai, tertutup bila batal', () {
      final now = DateTime.utc(2026, 12, 11, 3);
      expect(patientWindowOpen('in_progress', null, now), isTrue);
      expect(patientWindowOpen('completed', now.subtract(const Duration(hours: 23)), now), isTrue);
      expect(patientWindowOpen('completed', now.subtract(const Duration(hours: 25)), now), isFalse);
      expect(patientWindowOpen('cancelled', null, now), isFalse);
      expect(patientWindowOpen('no_show', null, now), isFalse);
    });

    test('pola pencarian meloloskan karakter khusus ILIKE', () {
      expect(likePattern(' ab%_\\c '), r'%ab\%\_\\c%');
    });
  });
}
