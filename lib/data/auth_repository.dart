import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/env.dart';
import '../core/errors.dart';
import '../models/account.dart';

/// Potret keadaan masuk saat ini: apa yang diketahui dari token dan profil.
class AuthSnapshot {
  final bool signedIn;
  final String? email;

  /// Metode autentikasi (amr) sesi ini: `password`, `otp`, `oauth`, `totp`, dst.
  final Set<String> methods;

  /// Sesi sudah aal2 (authenticator lolos).
  final bool aal2;

  /// Id faktor TOTP terverifikasi milik pengguna, bila ada.
  final String? totpFactorId;
  final Account? account;

  const AuthSnapshot({
    required this.signedIn,
    this.email,
    this.methods = const {},
    this.aal2 = false,
    this.totpFactorId,
    this.account,
  });

  const AuthSnapshot.guest() : this(signedIn: false);

  bool get viaPassword => methods.contains('password');
}

class TotpSetup {
  final String factorId;
  final String secret;
  final String uri;
  const TotpSetup({required this.factorId, required this.secret, required this.uri});
}

abstract class AuthRepository {
  /// Memberi tahu bila sesi berubah (masuk, keluar, MFA lolos). Tidak termasuk pembaruan token berkala.
  Stream<void> get authChanges;
  Future<AuthSnapshot> loadSnapshot();

  // User biasa: tanpa password.
  Future<void> signInWithGoogle();
  Future<void> sendEmailCode(String email);
  Future<void> verifyEmailCode(String email, String code);

  // Mitra (klinik, dokter, admin): password + authenticator.
  Future<void> signUpPartner(String email, String password);

  /// Memverifikasi email lalu keluar; mitra wajib masuk ulang dengan password.
  Future<void> verifyPartnerEmail(String email, String code);
  Future<void> signInPartner(String email, String password);
  Future<TotpSetup> enrollTotp();
  Future<void> verifyTotp(String factorId, String code);

  /// Mengirim kode 6 angka pemulihan password ke email.
  Future<void> sendPasswordReset(String email);

  /// Memverifikasi kode pemulihan, mengganti password, lalu keluar (mitra masuk ulang dengan
  /// password baru). Sesi pemulihan tidak pernah dianggap password-kuat. Bila akun punya
  /// authenticator, [totpCode] wajib karena server meminta aal2 untuk mengganti password.
  Future<void> resetPassword({required String email, required String code, required String newPassword, String? totpCode});

  Future<void> completeProfile({required String fullName, required String phone, required bool consent});
  Future<void> signOut();
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client) {
    _sub = _client.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.tokenRefreshed || _quiet) return;
      _changes.add(null);
    });
  }

  final SupabaseClient _client;
  final _changes = StreamController<void>.broadcast();
  late final StreamSubscription<AuthState> _sub;
  bool _quiet = false;
  static bool _googleReady = false;

  GoTrueClient get _auth => _client.auth;

  @override
  Stream<void> get authChanges => _changes.stream;

  Future<void> dispose() async {
    await _sub.cancel();
    await _changes.close();
  }

  @override
  Future<AuthSnapshot> loadSnapshot() async {
    final session = _auth.currentSession;
    final user = _auth.currentUser;
    if (session == null || user == null) return const AuthSnapshot.guest();

    final aal = _auth.mfa.getAuthenticatorAssuranceLevel();
    final methods = {for (final m in aal.currentAuthenticationMethods) m.method.code};

    // Hanya kolom milik sendiri; RLS membatasi ke baris pemanggil.
    final row = await _client.from('profiles').select('id, role, full_name, phone, consent_at').eq('id', user.id).maybeSingle();

    String? totpFactorId;
    for (final f in user.factors ?? const <Factor>[]) {
      if (f.factorType == FactorType.totp && f.status == FactorStatus.verified) {
        totpFactorId = f.id;
        break;
      }
    }

    return AuthSnapshot(
      signedIn: true,
      email: user.email,
      methods: methods,
      aal2: aal.currentLevel == AuthenticatorAssuranceLevels.aal2,
      totpFactorId: totpFactorId,
      account: row == null ? null : Account.fromRow(row),
    );
  }

  @override
  Future<void> signInWithGoogle() async {
    if (Env.googleWebClientId.isEmpty) {
      throw const AppException('google_off', 'Masuk dengan Google belum tersedia.');
    }
    if (kIsWeb) {
      await _auth.signInWithOAuth(OAuthProvider.google);
      return;
    }
    final google = GoogleSignIn.instance;
    if (!_googleReady) {
      await google.initialize(serverClientId: Env.googleWebClientId);
      _googleReady = true;
    }
    final GoogleSignInAccount account;
    try {
      account = await google.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return;
      rethrow;
    }
    final idToken = account.authentication.idToken;
    if (idToken == null) throw const AppException('google_token', 'Masuk dengan Google gagal. Coba lagi.');
    await _auth.signInWithIdToken(provider: OAuthProvider.google, idToken: idToken);
  }

  @override
  Future<void> sendEmailCode(String email) => _auth.signInWithOtp(email: email.trim(), shouldCreateUser: true);

  @override
  Future<void> verifyEmailCode(String email, String code) async {
    await _auth.verifyOTP(email: email.trim(), token: code.trim(), type: OtpType.email);
  }

  @override
  Future<void> signUpPartner(String email, String password) async {
    await _auth.signUp(email: email.trim(), password: password);
  }

  @override
  Future<void> verifyPartnerEmail(String email, String code) async {
    _quiet = true;
    try {
      await _auth.verifyOTP(email: email.trim(), token: code.trim(), type: OtpType.signup);
      await _auth.signOut();
    } finally {
      _quiet = false;
      _changes.add(null);
    }
  }

  @override
  Future<void> signInPartner(String email, String password) async {
    await _auth.signInWithPassword(email: email.trim(), password: password);
  }

  @override
  Future<TotpSetup> enrollTotp() async {
    // Faktor yang belum diverifikasi (pendaftaran terputus) dibersihkan dulu.
    final factors = await _auth.mfa.listFactors();
    for (final f in factors.all) {
      if (f.factorType == FactorType.totp && f.status == FactorStatus.unverified) {
        await _auth.mfa.unenroll(f.id);
      }
    }
    final res = await _auth.mfa.enroll(factorType: FactorType.totp, issuer: 'KlinikKu');
    final totp = res.totp;
    if (totp == null) throw const AppException('mfa_enroll', 'Pendaftaran authenticator gagal. Coba lagi.');
    return TotpSetup(factorId: res.id, secret: totp.secret, uri: totp.uri);
  }

  @override
  Future<void> verifyTotp(String factorId, String code) async {
    await _auth.mfa.challengeAndVerify(factorId: factorId, code: code.trim());
  }

  @override
  Future<void> sendPasswordReset(String email) => _auth.resetPasswordForEmail(email.trim());

  @override
  Future<void> resetPassword({required String email, required String code, required String newPassword, String? totpCode}) async {
    _quiet = true;
    try {
      await _auth.verifyOTP(email: email.trim(), token: code.trim(), type: OtpType.recovery);
      var changed = false;
      try {
        final totp = totpCode?.trim() ?? '';
        if (totp.isNotEmpty) {
          Factor? factor;
          for (final f in _auth.currentUser?.factors ?? const <Factor>[]) {
            if (f.factorType == FactorType.totp && f.status == FactorStatus.verified) factor = f;
          }
          if (factor == null) throw const AppException('mfa_none', 'Akun ini tidak memakai authenticator. Kosongkan kolom itu.');
          await _auth.mfa.challengeAndVerify(factorId: factor.id, code: totp);
        }
        await _auth.updateUser(UserAttributes(password: newPassword));
        changed = true;
      } finally {
        // Sesi pemulihan tidak dipertahankan. Password berhasil diganti: cabut SEMUA sesi akun
        // (termasuk milik pihak lain yang mungkin memegang password lama). Gagal: keluar lokal saja.
        try {
          await _auth.signOut(scope: changed ? SignOutScope.global : SignOutScope.local);
        } catch (_) {}
      }
    } finally {
      _quiet = false;
      _changes.add(null);
    }
  }

  @override
  Future<void> completeProfile({required String fullName, required String phone, required bool consent}) async {
    await _client.rpc('complete_profile', params: {'p_full_name': fullName, 'p_phone': phone, 'p_consent': consent});
  }

  @override
  Future<void> signOut() => _auth.signOut();
}
