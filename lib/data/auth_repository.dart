import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/logic.dart';
import '../models/models.dart';

/// Kesalahan yang aman ditampilkan ke pengguna.
class AppException implements Exception {
  final String message;
  const AppException(this.message);
  @override
  String toString() => message;
}

/// Ubah error Firebase menjadi pesan bahasa Indonesia tanpa membocorkan detail teknis.
String friendlyError(Object e) {
  if (e is AppException) return e.message;
  if (e is FirebaseAuthException) {
    return switch (e.code) {
      'invalid-email' => 'Format email tidak valid.',
      'user-disabled' => 'Akun ini dinonaktifkan.',
      'user-not-found' || 'wrong-password' || 'invalid-credential' => 'Email atau password salah.',
      'email-already-in-use' => 'Email sudah terdaftar. Silakan masuk.',
      'weak-password' => 'Password terlalu lemah (minimal 8 karakter).',
      'too-many-requests' => 'Terlalu banyak percobaan. Coba lagi beberapa saat.',
      'network-request-failed' => 'Tidak ada koneksi internet.',
      _ => 'Autentikasi gagal (${e.code}).',
    };
  }
  if (e is FirebaseException) {
    return switch (e.code) {
      'permission-denied' => 'Anda tidak memiliki akses untuk tindakan ini.',
      'unavailable' => 'Server tidak dapat dijangkau. Periksa koneksi internet.',
      'failed-precondition' => 'Indeks database belum dibuat. Jalankan: firebase deploy --only firestore',
      _ => 'Terjadi kesalahan (${e.code}).',
    };
  }
  return 'Terjadi kesalahan. Coba lagi.';
}

class AuthRepository {
  AuthRepository({FirebaseAuth? auth, FirebaseFirestore? db})
    : _auth = auth ?? FirebaseAuth.instance,
      _db = db ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  Stream<User?> authChanges() => _auth.authStateChanges();

  DocumentReference<Json> _userRef(String uid) => _db.collection('users').doc(uid);

  Stream<AppUser?> userStream(String uid) => _userRef(uid).snapshots().map((d) => d.exists ? AppUser.fromDoc(d) : null);

  Future<void> signIn(String email, String password) => _auth.signInWithEmailAndPassword(email: email.trim(), password: password);

  Future<void> signOut() => _auth.signOut();

  Future<void> resetPassword(String email) => _auth.sendPasswordResetEmail(email: email.trim());

  /// Cari clinicId dari kode. Boleh dipanggil sebelum login (rules: get publik, list ditolak).
  Future<String> clinicIdForCode(String code) async {
    final snap = await _db.collection('clinicCodes').doc(normalizeClinicCode(code)).get();
    final id = snap.data()?['clinicId'] as String?;
    if (id == null) throw const AppException('Kode klinik tidak ditemukan. Periksa kembali kodenya.');
    return id;
  }

  /// Pemilik baru mendaftar + membuat klinik.
  Future<void> registerClinicOwner({
    required String name,
    required String email,
    required String password,
    required String phone,
    required String clinicName,
  }) async {
    final cred = await _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
    try {
      await _userRef(cred.user!.uid).set({
        'name': name.trim(),
        'email': email.trim(),
        'phone': phone.trim(),
        'role': Roles.patient,
        'clinicId': null,
        'createdAt': FieldValue.serverTimestamp(),
      });
      await createClinic(uid: cred.user!.uid, clinicName: clinicName);
    } catch (e) {
      // Jangan tinggalkan akun setengah jadi yang tidak bisa dipakai.
      await cred.user?.delete().catchError((_) {});
      rethrow;
    }
  }

  /// Pasien/staf mendaftar dengan kode klinik. Selalu menjadi `patient`; role staf diatur pemilik.
  Future<void> registerWithCode({
    required String name,
    required String email,
    required String password,
    required String phone,
    required String code,
  }) async {
    final clinicId = await clinicIdForCode(code); // validasi kode sebelum membuat akun
    final cred = await _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
    try {
      await _userRef(cred.user!.uid).set({
        'name': name.trim(),
        'email': email.trim(),
        'phone': phone.trim(),
        'role': Roles.patient,
        'clinicId': clinicId,
        'createdAt': FieldValue.serverTimestamp(),
      });
      await _createOwnPatientRecord(clinicId, cred.user!.uid, name.trim(), phone.trim());
    } catch (e) {
      await cred.user?.delete().catchError((_) {});
      rethrow;
    }
  }

  /// Akun yang sudah ada tapi belum punya klinik bergabung dengan kode.
  Future<void> joinClinic(AppUser user, String code) async {
    final clinicId = await clinicIdForCode(code);
    await _userRef(user.uid).update({'clinicId': clinicId});
    await _createOwnPatientRecord(clinicId, user.uid, user.name, user.phone);
  }

  /// Akun yang sudah ada (tanpa klinik) membuat klinik dan menjadi owner — satu batch atomik.
  Future<void> createClinic({required String uid, required String clinicName}) async {
    final clinicRef = _db.collection('clinics').doc();
    String? code;
    for (var i = 0; i < 5 && code == null; i++) {
      final c = generateClinicCode();
      if (!(await _db.collection('clinicCodes').doc(c).get()).exists) code = c;
    }
    if (code == null) throw const AppException('Gagal membuat kode klinik. Coba lagi.');

    final batch = _db.batch()
      ..set(clinicRef, {
        'name': clinicName.trim(),
        'code': code,
        'ownerId': uid,
        'slotMinutes': 30,
        'colorValue': Clinic.defaultColor,
        'createdAt': FieldValue.serverTimestamp(),
      })
      ..set(_db.collection('clinicCodes').doc(code), {'clinicId': clinicRef.id})
      ..update(_userRef(uid), {'clinicId': clinicRef.id, 'role': Roles.owner});
    await batch.commit();

    // Layanan awal agar klinik langsung bisa membuat tagihan. Bisa diubah di Pengaturan.
    final services = clinicRef.collection('services');
    await Future.wait([
      services.add({'name': 'Konsultasi Umum', 'price': 50000, 'active': true}),
      services.add({'name': 'Tindakan Ringan', 'price': 100000, 'active': true}),
      services.add({'name': 'Obat (per resep)', 'price': 35000, 'active': true}),
    ]);
  }

  Future<void> _createOwnPatientRecord(String clinicId, String uid, String name, String phone) async {
    final clinic = _db.collection('clinics').doc(clinicId);
    await _db.runTransaction((tx) async {
      final counter = clinic.collection('counters').doc('mrn');
      final patientRef = clinic.collection('patients').doc(uid);
      final existing = await tx.get(patientRef);
      if (existing.exists) return;
      final n = ((await tx.get(counter)).data()?['value'] as num? ?? 0).toInt() + 1;
      tx.set(counter, {'value': n});
      tx.set(patientRef, {
        'mrn': formatMrn(n),
        'name': name,
        'nameLower': name.toLowerCase(),
        'phone': phone,
        'userId': uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// Ubah profil sendiri; ikut memperbarui data pasien di klinik bila ada.
  Future<void> updateProfile(AppUser user) async {
    final batch = _db.batch()..update(_userRef(user.uid), user.profileMap());
    if (user.clinicId != null && user.role == Roles.patient) {
      final p = _db.collection('clinics').doc(user.clinicId).collection('patients').doc(user.uid);
      batch.set(p, {
        'name': user.name,
        'nameLower': user.name.toLowerCase(),
        'phone': user.phone,
        'address': user.address,
        'gender': user.gender,
        'birthDate': user.birthDate == null ? null : Timestamp.fromDate(user.birthDate!),
      }, SetOptions(merge: true));
    }
    await batch.commit();
  }
}
