@Tags(['integration'])
library;

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:klinikku/core/errors.dart';
import 'package:klinikku/data/auth_repository.dart';

import 'helpers.dart';

// Batas max_frequency email di GoTrue lokal adalah 1 detik per pengguna.
Future<void> _pause() => Future<void>.delayed(const Duration(milliseconds: 1500));

Future<String> _signInErrorCode(SupabaseAuthRepository repo, String email, String password) async {
  try {
    await repo.signInPartner(email, password);
  } catch (e) {
    return toAppException(e).code;
  }
  return 'BERHASIL_MASUK';
}

void main() {
  final rnd = Random.secure();
  final attackerPassword = List.generate(24, (_) => 'abcdefghijkmnpqrstuvwxyz23456789'[rnd.nextInt(32)]).join();

  test('penyerang mendaftar lebih dulu: password penyerang tidak berlaku setelah korban konfirmasi lewat kode', () async {
    final email = 'korban${DateTime.now().millisecondsSinceEpoch}@contoh.test';
    final attackerRepo = SupabaseAuthRepository(newClient());
    final victimRepo = SupabaseAuthRepository(newClient());

    await attackerRepo.signUpPartner(email, attackerPassword);
    final signupCode = await readCode(email);

    // Kontrol: sebelum ada yang mengonfirmasi, penyerang mendapat galat berbeda.
    expect(await _signInErrorCode(attackerRepo, email, attackerPassword), 'email_not_confirmed');

    await _pause();
    await victimRepo.sendEmailCode(email);
    final victimCode = await readCode(email, exclude: {signupCode});
    await victimRepo.verifyEmailCode(email, victimCode);
    // Kontrol positif: korban benar-benar masuk (akun terkonfirmasi), jadi skenario valid.
    final victim = await victimRepo.loadSnapshot();
    expect(victim.signedIn, isTrue);
    expect(victim.email, email);

    expect(await _signInErrorCode(attackerRepo, email, attackerPassword), 'invalid_credentials');
    expect((await attackerRepo.loadSnapshot()).signedIn, isFalse);

    await attackerRepo.dispose();
    await victimRepo.dispose();
  });

  test('urutan terbalik: korban minta kode dulu, penyerang signUp, korban verifikasi -> password penyerang tidak berlaku', () async {
    final email = 'terbalik${DateTime.now().millisecondsSinceEpoch}@contoh.test';
    final attackerRepo = SupabaseAuthRepository(newClient());
    final victimRepo = SupabaseAuthRepository(newClient());

    await victimRepo.sendEmailCode(email); // akun dibuat, belum terkonfirmasi
    final victimCode = await readCode(email);
    await _pause();
    await attackerRepo.signUpPartner(email, attackerPassword);
    // signUp pada email yang sudah ada tidak memasang password penyerang (galat sama dengan password salah).
    expect(await _signInErrorCode(attackerRepo, email, attackerPassword), 'invalid_credentials');

    // Korban memverifikasi kode yang ia terima (kode pertama; bila sudah diganti signUp, pakai kode terbaru).
    try {
      await victimRepo.verifyEmailCode(email, victimCode);
    } catch (_) {
      final latest = await readCode(email, exclude: {victimCode});
      await victimRepo.verifyEmailCode(email, latest);
    }
    final victim = await victimRepo.loadSnapshot();
    expect(victim.signedIn, isTrue);
    expect(victim.email, email);

    expect(await _signInErrorCode(attackerRepo, email, attackerPassword), 'invalid_credentials');
    expect((await attackerRepo.loadSnapshot()).signedIn, isFalse);

    await attackerRepo.dispose();
    await victimRepo.dispose();
  });
}
