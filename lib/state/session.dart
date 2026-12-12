import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/auth_repository.dart';
import '../models/account.dart';

enum SessionStage { loading, loadFailed, guest, needsProfile, needsMfaEnroll, needsMfaCode, needsPasswordSignIn, ready }

/// Menentukan tahap sesi dari potret autentikasi (fungsi murni, mudah dites).
///
/// Hak mitra (klinik, dokter, admin) hanya efektif bila sesi masuk dengan password
/// DAN lolos authenticator (aal2). Sesi lewat kode email atau Google tidak pernah
/// memenuhi alur mitra, sekalipun kemudian memasukkan authenticator (amr tanpa `password`).
SessionStage computeStage(AuthSnapshot s) {
  if (!s.signedIn) return SessionStage.guest;
  final role = s.account?.role ?? Role.user;

  // Calon mitra: role masih `user` tetapi masuk memakai password (pendaftaran mitra).
  final partnerPath = role.isPartner || s.viaPassword;
  if (!partnerPath) {
    return (s.account?.isComplete ?? false) ? SessionStage.ready : SessionStage.needsProfile;
  }
  if (!s.viaPassword) return SessionStage.needsPasswordSignIn;
  if (s.totpFactorId == null) return SessionStage.needsMfaEnroll;
  if (!s.aal2) return SessionStage.needsMfaCode;
  return SessionStage.ready;
}

class Session extends ChangeNotifier {
  Session(this._repo) {
    _sub = _repo.authChanges.listen((_) => refresh());
    refresh();
  }

  final AuthRepository _repo;
  late final StreamSubscription<void> _sub;
  SessionStage _stage = SessionStage.loading;
  AuthSnapshot _snapshot = const AuthSnapshot.guest();
  int _generation = 0;
  Future<void>? _running;
  bool _disposed = false;

  SessionStage get stage => _stage;
  Account? get account => _snapshot.account;
  Role? get role => _snapshot.account?.role;
  String? get email => _snapshot.email;
  String? get totpFactorId => _snapshot.totpFactorId;

  /// Masuk memakai password (jalur mitra: klinik, dokter, admin, atau calon mitra).
  bool get viaPassword => _snapshot.viaPassword;

  /// Memuat ulang keadaan masuk. Permintaan yang tumpang tindih digabung: hasil yang
  /// diterapkan selalu dari pemuatan terbaru, dan semua pemanggil menunggu sampai itu selesai.
  Future<void> refresh() {
    _generation++;
    return _running ??= _drain();
  }

  Future<void> _drain() async {
    try {
      while (!_disposed) {
        final generation = _generation;
        AuthSnapshot snap;
        try {
          snap = await _repo.loadSnapshot();
        } catch (_) {
          if (_disposed) return;
          if (generation != _generation) continue; // ada permintaan baru (mis. keluar) selagi memuat
          // Galat sementara (mis. offline). Pengguna dengan sesi tersimpan tidak boleh melihat UI tamu:
          // pemuatan pertama gagal -> loadFailed (ada tombol coba lagi); selanjutnya keadaan terakhir dipertahankan.
          if (_stage == SessionStage.loading) {
            _stage = SessionStage.loadFailed;
            notifyListeners();
          }
          return;
        }
        if (_disposed) return;
        if (generation != _generation) continue; // ada permintaan baru selagi memuat
        _snapshot = snap;
        _stage = computeStage(snap);
        notifyListeners();
        return;
      }
    } finally {
      _running = null;
    }
  }

  Future<void> signOut() async {
    await _repo.signOut();
    await refresh();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub.cancel();
    super.dispose();
  }
}
