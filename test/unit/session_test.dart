import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/data/auth_repository.dart';
import 'package:klinikku/models/account.dart';
import 'package:klinikku/state/session.dart';

import '../fakes/fake_auth_repository.dart';

Future<Session> sessionFor(AuthSnapshot snap) async {
  final repo = FakeAuthRepository()..snapshot = snap;
  final session = Session(repo);
  expect(session.stage, SessionStage.loading);
  await session.refresh();
  return session;
}

void main() {
  group('pengguna biasa (tanpa password)', () {
    test('tanpa sesi: guest', () async {
      expect((await sessionFor(const AuthSnapshot.guest())).stage, SessionStage.guest);
    });

    test('login kode email, profil belum lengkap: needsProfile', () async {
      final s = await sessionFor(fakeSnapshot(consent: false));
      expect(s.stage, SessionStage.needsProfile);
    });

    test('baris profil belum ada: needsProfile', () async {
      final s = await sessionFor(fakeSnapshot(withAccount: false));
      expect(s.stage, SessionStage.needsProfile);
    });

    test('profil lengkap: ready dan role user', () async {
      final s = await sessionFor(fakeSnapshot());
      expect(s.stage, SessionStage.ready);
      expect(s.role, Role.user);
      expect(s.account?.fullName, 'Budi Santoso');
    });

    test('login Google (amr oauth): ready', () async {
      expect((await sessionFor(fakeSnapshot(methods: {'oauth'}))).stage, SessionStage.ready);
    });
  });

  group('mitra (klinik, dokter, admin)', () {
    for (final role in [Role.clinic, Role.doctor, Role.admin]) {
      test('${role.name}: password tanpa TOTP terdaftar -> needsMfaEnroll', () async {
        final s = await sessionFor(fakeSnapshot(methods: {'password'}, role: role));
        expect(s.stage, SessionStage.needsMfaEnroll);
      });

      test('${role.name}: password + TOTP terdaftar tetapi aal1 -> needsMfaCode', () async {
        final s = await sessionFor(fakeSnapshot(methods: {'password'}, role: role, totpFactorId: 'f1'));
        expect(s.stage, SessionStage.needsMfaCode);
      });

      test('${role.name}: password + TOTP lulus (aal2) -> ready', () async {
        final s = await sessionFor(fakeSnapshot(methods: {'password', 'totp'}, aal2: true, role: role, totpFactorId: 'f1'));
        expect(s.stage, SessionStage.ready);
        expect(s.role, role);
      });

      test('${role.name}: masuk lewat kode email -> needsPasswordSignIn', () async {
        final s = await sessionFor(fakeSnapshot(methods: {'otp'}, role: role));
        expect(s.stage, SessionStage.needsPasswordSignIn);
      });

      test('${role.name}: kode email lalu authenticator (aal2 tanpa password) tetap needsPasswordSignIn', () async {
        // Review Focus #1: akun mitra yang masuk lewat kode email lalu memasukkan
        // authenticator tetap berada di bawah hak mitra.
        final s = await sessionFor(fakeSnapshot(methods: {'otp', 'totp'}, aal2: true, role: role, totpFactorId: 'f1'));
        expect(s.stage, SessionStage.needsPasswordSignIn);
      });

      test('${role.name}: login Google tidak memenuhi alur mitra', () async {
        final s = await sessionFor(fakeSnapshot(methods: {'oauth'}, role: role));
        expect(s.stage, SessionStage.needsPasswordSignIn);
      });
    }
  });

  group('calon mitra (role masih user, memakai password)', () {
    test('password tanpa TOTP -> needsMfaEnroll', () async {
      final s = await sessionFor(fakeSnapshot(methods: {'password'}, consent: false));
      expect(s.stage, SessionStage.needsMfaEnroll);
    });

    test('password + aal2 -> ready (bukan needsProfile)', () async {
      final s = await sessionFor(fakeSnapshot(methods: {'password', 'totp'}, aal2: true, totpFactorId: 'f1', consent: false));
      expect(s.stage, SessionStage.ready);
      expect(s.role, Role.user);
    });
  });

  test('keluar mengembalikan ke guest', () async {
    final repo = FakeAuthRepository()..snapshot = fakeSnapshot();
    final s = Session(repo);
    await s.refresh();
    expect(s.stage, SessionStage.ready);
    await s.signOut();
    expect(s.stage, SessionStage.guest);
  });

  test('perubahan auth dari repositori memperbarui stage dan memberi tahu pendengar', () async {
    final repo = FakeAuthRepository();
    final s = Session(repo);
    await s.refresh();
    var notified = 0;
    s.addListener(() => notified++);
    repo.snapshot = fakeSnapshot();
    repo.emit();
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(s.stage, SessionStage.ready);
    expect(notified, greaterThan(0));
  });

  test('pemuatan pertama gagal: loadFailed (bukan guest), lalu coba lagi berhasil', () async {
    final repo = _ControlledRepo()..failNext = true;
    final s = Session(repo); // pemuatan awal gagal
    await Future<void>.delayed(Duration.zero);
    expect(s.stage, SessionStage.loadFailed);

    repo.failNext = true;
    await s.refresh();
    expect(s.stage, SessionStage.loadFailed, reason: 'gagal lagi tetap loadFailed');

    repo.snapshot = fakeSnapshot();
    await s.refresh();
    expect(s.stage, SessionStage.ready);
  });

  test('galat sesudah berhasil memuat mempertahankan keadaan terakhir', () async {
    final repo = _ControlledRepo()..snapshot = fakeSnapshot();
    final s = Session(repo);
    await s.refresh();
    repo.failNext = true;
    await s.refresh();
    expect(s.stage, SessionStage.ready);
  });

  test('regresi: dari ready, keluar saat refresh berjalan lalu refresh itu gagal -> akhirnya guest', () async {
    final repo = _ControlledRepo()..snapshot = fakeSnapshot();
    final s = Session(repo);
    await s.refresh();
    expect(s.stage, SessionStage.ready);

    repo.manual = true; // refresh berikutnya tertahan
    final refreshing = s.refresh();
    await Future<void>.delayed(Duration.zero);
    expect(repo.pending, hasLength(1));

    repo.manual = false;
    final signingOut = s.signOut(); // repo.signOut -> guest, lalu refresh baru
    await Future<void>.delayed(Duration.zero);
    repo.pending.first.completeError(StateError('jaringan putus')); // refresh lama gagal belakangan
    await Future.wait([refreshing, signingOut]);
    expect(s.stage, SessionStage.guest);
  });

  test('dua refresh bertumpuk: hasil terbaru yang berlaku dan semua pemanggil menunggu', () async {
    final repo = _ControlledRepo(manual: true);
    final s = Session(repo);
    await Future<void>.delayed(Duration.zero);
    final first = s.refresh();
    final second = s.refresh();
    await Future<void>.delayed(Duration.zero);
    // Pemuatan lama selesai dengan data basi, yang baru dengan data terbaru.
    repo.pending[0].complete(const AuthSnapshot.guest());
    await Future<void>.delayed(Duration.zero);
    for (var i = 1; i < repo.pending.length; i++) {
      if (!repo.pending[i].isCompleted) repo.pending[i].complete(fakeSnapshot());
    }
    await Future.wait([first, second]);
    expect(s.stage, SessionStage.ready);
  });
}

/// Repositori yang pemuatannya bisa digagalkan atau ditahan (mode manual).
class _ControlledRepo extends FakeAuthRepository {
  _ControlledRepo({this.manual = false});
  bool manual;
  bool failNext = false;
  final pending = <Completer<AuthSnapshot>>[];

  @override
  Future<AuthSnapshot> loadSnapshot() {
    if (failNext) {
      failNext = false;
      return Future.error(StateError('rahasia internal'));
    }
    if (manual) {
      final c = Completer<AuthSnapshot>();
      pending.add(c);
      return c.future;
    }
    return super.loadSnapshot();
  }
}
