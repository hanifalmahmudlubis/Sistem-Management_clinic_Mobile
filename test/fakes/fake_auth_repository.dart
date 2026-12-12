import 'dart:async';

import 'package:klinikku/data/auth_repository.dart';
import 'package:klinikku/models/account.dart';

/// Repositori palsu untuk tes unit/widget. Atur [snapshot] lalu panggil [emit].
class FakeAuthRepository implements AuthRepository {
  AuthSnapshot snapshot = const AuthSnapshot.guest();
  final _changes = StreamController<void>.broadcast();

  final calls = <String>[];
  Object? failWith;
  int snapshotLoads = 0;

  void emit() => _changes.add(null);

  @override
  Stream<void> get authChanges => _changes.stream;

  @override
  Future<AuthSnapshot> loadSnapshot() async {
    snapshotLoads++;
    return snapshot;
  }

  Future<void> _record(String call) async {
    calls.add(call);
    final f = failWith;
    if (f != null) throw f;
  }

  @override
  Future<void> signInWithGoogle() => _record('google');

  @override
  Future<void> sendEmailCode(String email) => _record('sendEmailCode:$email');

  @override
  Future<void> verifyEmailCode(String email, String code) => _record('verifyEmailCode:$email:$code');

  @override
  Future<void> signUpPartner(String email, String password) => _record('signUpPartner:$email:$password');

  @override
  Future<void> verifyPartnerEmail(String email, String code) => _record('verifyPartnerEmail:$email:$code');

  @override
  Future<void> signInPartner(String email, String password) => _record('signInPartner:$email');

  @override
  Future<TotpSetup> enrollTotp() async {
    await _record('enrollTotp');
    return const TotpSetup(factorId: 'f1', secret: 'JBSWY3DPEHPK3PXP', uri: 'otpauth://totp/KlinikKu:a@b.co?secret=JBSWY3DPEHPK3PXP');
  }

  @override
  Future<void> verifyTotp(String factorId, String code) => _record('verifyTotp:$factorId:$code');

  @override
  Future<void> sendPasswordReset(String email) => _record('sendPasswordReset:$email');

  @override
  Future<void> resetPassword({required String email, required String code, required String newPassword, String? totpCode}) =>
      _record('resetPassword:$email:$code:$newPassword:${totpCode ?? ''}');

  @override
  Future<void> completeProfile({required String fullName, required String phone, required bool consent}) =>
      _record('completeProfile:$fullName:$phone:$consent');

  @override
  Future<void> signOut() async {
    await _record('signOut');
    snapshot = const AuthSnapshot.guest();
  }
}

Account fakeAccount({Role role = Role.user, bool consent = true, String id = 'u1'}) => Account(
  id: id,
  role: role,
  fullName: consent ? 'Budi Santoso' : null,
  phone: consent ? '081234567890' : null,
  consentAt: consent ? DateTime(2026, 12, 10) : null,
);

AuthSnapshot fakeSnapshot({
  Set<String> methods = const {'otp'},
  bool aal2 = false,
  String? totpFactorId,
  Role role = Role.user,
  bool consent = true,
  bool withAccount = true,
  String id = 'u1',
}) => AuthSnapshot(
  signedIn: true,
  email: 'a@b.co',
  methods: methods,
  aal2: aal2,
  totpFactorId: totpFactorId,
  account: withAccount ? fakeAccount(role: role, consent: consent, id: id) : null,
);
