// lib/services/auth_service.dart
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/user_model.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  
  // Mendapatkan user saat ini
  User? get currentUser => _auth.currentUser;
  
  // Stream untuk status autentikasi
  Stream<User?> get authStateChanges => _auth.authStateChanges();
  
  // Registrasi dengan email dan password
  Future<UserCredential> registerWithEmailAndPassword({
    required String email,
    required String password,
    required String name,
    required String phone,
    required String address,
    String role = 'user', // Default role adalah 'user'
  }) async {
    try {
      // Buat user di Firebase Auth
      final UserCredential userCredential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      
      // Simpan data user di Firestore
      if (userCredential.user != null) {
        await _saveUserToFirestore(
          uid: userCredential.user!.uid,
          email: email,
          name: name,
          phone: phone,
          address: address,
          role: role,
        );
      }
      
      return userCredential;
    } catch (e) {
      rethrow;
    }
  }
  
  // Login dengan email dan password
  Future<UserCredential> loginWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    try {
      return await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
    } catch (e) {
      rethrow;
    }
  }
  
  // Logout
  Future<void> signOut() async {
    await _auth.signOut();
  }
  
  // Reset password
  Future<void> resetPassword(String email) async {
    await _auth.sendPasswordResetEmail(email: email);
  }
  
  // Menyimpan data user ke Firestore
  Future<void> _saveUserToFirestore({
    required String uid,
    required String email,
    required String name,
    required String phone,
    required String address,
    required String role,
  }) async {
    final DateTime now = DateTime.now();
    
    final UserModel newUser = UserModel(
      uid: uid,
      name: name,
      email: email,
      phone: phone,
      address: address,
      role: role,
      createdAt: now,
      updatedAt: now,
    );
    
    await _firestore.collection('users').doc(uid).set(newUser.toMap());
  }
  
  // Mendapatkan role user
  Future<String> getUserRole() async {
  if (currentUser == null) return '';
  try {
    final DocumentSnapshot doc = await _firestore
        .collection('users')
        .doc(currentUser!.uid)
        .get();
    if (doc.exists) {
      final data = doc.data() as Map<String, dynamic>;
      print('Firestore user data for UID ${currentUser!.uid}: $data'); // Log data
      return data['role'] ?? 'user';
    } else {
      print('No user document found for UID: ${currentUser!.uid}');
    }
    return 'user';
  } catch (e) {
    print('Error getting user role: $e');
    return 'user';
  }
}
  
  // Mendapatkan model user lengkap
  Future<UserModel?> getCurrentUserModel() async {
    if (currentUser == null) return null;
    
    try {
      final DocumentSnapshot doc = await _firestore
          .collection('users')
          .doc(currentUser!.uid)
          .get();
      
      if (doc.exists) {
        return UserModel.fromMap(doc.data() as Map<String, dynamic>, currentUser!.uid);
      }
      
      return null;
    } catch (e) {
      return null;
    }
  }

  
}