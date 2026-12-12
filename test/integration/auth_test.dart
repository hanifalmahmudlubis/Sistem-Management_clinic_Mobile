@Tags(['integration'])
library;

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/errors.dart';
import 'package:klinikku/data/auth_repository.dart';
import 'package:klinikku/models/account.dart';
import 'package:klinikku/state/session.dart' as app;
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import 'helpers.dart';

String _randomPassword() {
  final rnd = Random.secure();
  return List.generate(24, (_) => 'abcdefghijkmnpqrstuvwxyz23456789'[rnd.nextInt(32)]).join();
}

void main() {
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final clients = <SupabaseClient>[];

  SupabaseAuthRepository newRepo() {
    final c = newClient();
    clients.add(c);
    return SupabaseAuthRepository(c);
  }

  tearDownAll(() async {
    for (final c in clients) {
      await c.dispose();
    }
  });

  test('user: kode email -> needsProfile -> lengkapi profil -> ready (tanpa password)', () async {
    final email = 'user$stamp@contoh.test';
    final repo = newRepo();
    final session = app.Session(repo);
    await session.refresh();
    expect(session.stage, app.SessionStage.guest);

    await repo.sendEmailCode(email);
    final code = await readCode(email);
    await repo.verifyEmailCode(email, code);
    await session.refresh();
    expect(session.stage, app.SessionStage.needsProfile);
    expect(session.role, Role.user);
    final snap = await repo.loadSnapshot();
    expect(snap.viaPassword, isFalse);

    // Tanpa persetujuan: ditolak server dengan pesan aman.
    await expectLater(
      repo.completeProfile(fullName: 'Budi Santoso', phone: '081234567890', consent: false),
      throwsA(isA<Object>().having((e) => toAppException(e).code, 'code', 'consent_required')),
    );

    await repo.completeProfile(fullName: 'Budi Santoso', phone: '081234567890', consent: true);
    await session.refresh();
    expect(session.stage, app.SessionStage.ready);
    expect(session.account?.fullName, 'Budi Santoso');

    await session.signOut();
    expect(session.stage, app.SessionStage.guest);
    session.dispose();
    await repo.dispose();
  });

  test('mitra: password 11 karakter ditolak server', () async {
    final repo = newRepo();
    await expectLater(
      repo.signUpPartner('pendek$stamp@contoh.test', 'abcdefghijk'),
      throwsA(isA<Object>().having((e) => toAppException(e).code, 'code', 'weak_password')),
    );
    await repo.dispose();
  });

  test('mitra: daftar -> verifikasi -> masuk password -> TOTP -> aal2; lalu kode email tidak cukup', () async {
    final email = 'mitra$stamp@contoh.test';
    final password = _randomPassword();
    final repo = newRepo();
    final session = app.Session(repo);

    await repo.signUpPartner(email, password);
    final signupCode = await readCode(email);
    await repo.verifyPartnerEmail(email, signupCode);
    await session.refresh();
    expect(session.stage, app.SessionStage.guest, reason: 'setelah verifikasi, mitra harus masuk lagi dengan password');

    // Belum bisa masuk bila password salah.
    await expectLater(
      repo.signInPartner(email, 'salah-salah-salah'),
      throwsA(isA<Object>().having((e) => toAppException(e).message, 'message', 'Email atau password salah.')),
    );

    await repo.signInPartner(email, password);
    await session.refresh();
    expect(session.stage, app.SessionStage.needsMfaEnroll);

    final setup = await repo.enrollTotp();
    // Pendaftaran terputus lalu diulang: faktor lama dibersihkan, yang baru dipakai.
    final setup2 = await repo.enrollTotp();
    expect(setup2.factorId, isNot(setup.factorId));
    await repo.verifyTotp(setup2.factorId, totp(setup2.secret));
    await session.refresh();
    expect(session.stage, app.SessionStage.ready, reason: 'calon mitra: aal2 + password');
    final snap = await repo.loadSnapshot();
    expect(snap.aal2, isTrue);
    expect(snap.methods, containsAll(['password', 'totp']));
    expect(snap.totpFactorId, setup2.factorId);

    // Masuk baru dengan password: kembali ke aal1 dan wajib kode authenticator.
    await session.signOut();
    await repo.signInPartner(email, password);
    await session.refresh();
    expect(session.stage, app.SessionStage.needsMfaCode);
    expect(session.totpFactorId, setup2.factorId);
    await expectLater(repo.verifyTotp(setup2.factorId, '000000'), throwsA(isA<Object>()));
    await repo.verifyTotp(setup2.factorId, totp(setup2.secret));
    await session.refresh();
    expect(session.stage, app.SessionStage.ready);

    // Review Focus #1: akun klinik masuk lewat kode email lalu memasukkan authenticator tetap ditolak.
    await setRole(email, 'clinic');
    await session.signOut();
    await repo.sendEmailCode(email);
    final otpCode = await readCode(email, exclude: {signupCode});
    await repo.verifyEmailCode(email, otpCode);
    await session.refresh();
    expect(session.role, Role.clinic);
    expect(session.stage, app.SessionStage.needsPasswordSignIn);
    expect(session.totpFactorId, isNotNull);
    await repo.verifyTotp(session.totpFactorId!, totp(setup2.secret));
    await session.refresh();
    final viaOtp = await repo.loadSnapshot();
    expect(viaOtp.aal2, isTrue, reason: 'authenticator lolos, tetapi sesi tidak memakai password');
    expect(viaOtp.methods, isNot(contains('password')));
    expect(session.stage, app.SessionStage.needsPasswordSignIn, reason: 'tetap di bawah hak mitra');

    // Masuk dengan password + authenticator memberi hak klinik penuh.
    await session.signOut();
    await repo.signInPartner(email, password);
    await session.refresh();
    expect(session.stage, app.SessionStage.needsMfaCode);
    await repo.verifyTotp(session.totpFactorId!, totp(setup2.secret));
    await session.refresh();
    expect(session.stage, app.SessionStage.ready);
    expect(session.role, Role.clinic);

    await session.signOut();
    session.dispose();
    await repo.dispose();
  });

  test('pemulihan password lewat kode email (dengan authenticator wajib kode TOTP)', () async {
    final email = 'pulih$stamp@contoh.test';
    final oldPassword = _randomPassword();
    final newPassword = _randomPassword();
    final repo = newRepo();

    // Siapkan mitra dengan authenticator.
    await repo.signUpPartner(email, oldPassword);
    final signupCode = await readCode(email);
    await repo.verifyPartnerEmail(email, signupCode);
    await repo.signInPartner(email, oldPassword);
    final setup = await repo.enrollTotp();
    await repo.verifyTotp(setup.factorId, totp(setup.secret));
    await repo.signOut();

    // Tanpa kode authenticator: server menolak ganti password (aal2 wajib); password lama tetap berlaku.
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    await repo.sendPasswordReset(email);
    final code1 = await readCode(email, exclude: {signupCode});
    await expectLater(
      repo.resetPassword(email: email, code: code1, newPassword: newPassword),
      throwsA(isA<Object>().having((e) => toAppException(e).code, 'code', 'insufficient_aal')),
    );
    expect((await repo.loadSnapshot()).signedIn, isFalse, reason: 'sesi pemulihan tidak dipertahankan');
    await repo.signInPartner(email, oldPassword);
    await repo.signOut();

    // Dengan kode authenticator: berhasil, lalu hanya password baru yang berlaku.
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    await repo.sendPasswordReset(email);
    final code2 = await readCode(email, exclude: {signupCode, code1});
    await repo.resetPassword(email: email, code: code2, newPassword: newPassword, totpCode: totp(setup.secret));
    final after = await repo.loadSnapshot();
    expect(after.signedIn, isFalse);
    await expectLater(repo.signInPartner(email, oldPassword), throwsA(isA<Object>()));
    await repo.signInPartner(email, newPassword);
    final snap = await repo.loadSnapshot();
    expect(snap.methods, contains('password'));
    expect(snap.aal2, isFalse, reason: 'masuk password baru tetap wajib authenticator');
    expect(app.computeStage(snap), app.SessionStage.needsMfaCode);
    await repo.signOut();

    // Kode salah ditolak dengan pesan aman.
    await expectLater(
      repo.resetPassword(email: email, code: '000000', newPassword: newPassword),
      throwsA(isA<Object>().having((e) => toAppException(e).code, 'code', 'otp_expired')),
    );
    await repo.dispose();
  });

  test('ganti password lewat pemulihan mencabut sesi lain milik akun yang sama', () async {
    final email = 'cabut$stamp@contoh.test';
    final oldPassword = _randomPassword();
    final newPassword = _randomPassword();
    final first = newRepo();
    await first.signUpPartner(email, oldPassword);
    final signupCode = await readCode(email);
    await first.verifyPartnerEmail(email, signupCode);

    // Dua sesi terpisah untuk akun yang sama (mis. milik pemilik dan pihak yang memegang password lama).
    final otherClient = newClient();
    final other = SupabaseAuthRepository(otherClient);
    await first.signInPartner(email, oldPassword);
    await other.signInPartner(email, oldPassword);
    expect((await otherClient.auth.getUser()).user?.email, email);

    // Reset di klien ketiga.
    final recovering = newRepo();
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    await recovering.sendPasswordReset(email);
    final code = await readCode(email, exclude: {signupCode});
    await recovering.resetPassword(email: email, code: code, newPassword: newPassword);
    expect((await recovering.loadSnapshot()).signedIn, isFalse);

    // Sesi lain tidak bisa lagi dipakai maupun di-refresh.
    await expectLater(otherClient.auth.getUser(), throwsA(isA<Object>()));
    await expectLater(otherClient.auth.refreshSession(), throwsA(isA<Object>()));
    await expectLater(first.signInPartner(email, oldPassword), throwsA(isA<Object>()));
    await first.signInPartner(email, newPassword);
    await other.dispose();
  });
}
