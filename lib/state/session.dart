import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../data/auth_repository.dart';
import '../data/clinic_repository.dart';
import '../models/models.dart';

enum SessionStatus { loading, signedOut, noProfile, noClinic, ready }

/// Sumber kebenaran untuk user yang login + klinik aktif. Mendengarkan perubahan secara real-time,
/// jadi perubahan role atau pengaturan klinik langsung terlihat tanpa login ulang.
class Session extends ChangeNotifier {
  Session(this.auth, {FirebaseFirestore? db}) : _db = db {
    _authSub = auth.authChanges().listen(_onAuth);
  }

  final AuthRepository auth;
  final FirebaseFirestore? _db; // diisi saat test (fake Firestore)
  StreamSubscription<User?>? _authSub;
  StreamSubscription<AppUser?>? _userSub;
  StreamSubscription<Clinic>? _clinicSub;

  SessionStatus status = SessionStatus.loading;
  AppUser? user;
  Clinic? clinic;
  ClinicRepository? repo;

  void _onAuth(User? u) {
    _userSub?.cancel();
    _clinicSub?.cancel();
    user = null;
    clinic = null;
    repo = null;
    if (u == null) {
      _set(SessionStatus.signedOut);
      return;
    }
    _set(SessionStatus.loading);
    _userSub = auth.userStream(u.uid).listen(_onUser, onError: (_) => _set(SessionStatus.noProfile));
  }

  void _onUser(AppUser? u) {
    user = u;
    if (u == null) return _set(SessionStatus.noProfile);
    final cid = u.clinicId;
    if (cid == null || cid.isEmpty) {
      _clinicSub?.cancel();
      clinic = null;
      repo = null;
      return _set(SessionStatus.noClinic);
    }
    if (repo?.clinicId != cid) {
      _clinicSub?.cancel();
      repo = ClinicRepository(cid, db: _db);
      _clinicSub = repo!.clinicStream().listen((c) {
        clinic = c;
        _set(SessionStatus.ready);
      }, onError: (_) => _set(SessionStatus.noClinic));
    } else if (clinic != null) {
      _set(SessionStatus.ready);
    }
  }

  void _set(SessionStatus s) {
    status = s;
    notifyListeners();
  }

  Future<void> signOut() => auth.signOut();

  @override
  void dispose() {
    _authSub?.cancel();
    _userSub?.cancel();
    _clinicSub?.cancel();
    super.dispose();
  }
}
