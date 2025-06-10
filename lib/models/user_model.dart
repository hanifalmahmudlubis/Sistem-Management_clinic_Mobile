// lib/models/user_model.dart
import 'package:cloud_firestore/cloud_firestore.dart';
class UserModel {
  final String uid;
  final String name;
  final String email;
  final String phone;
  final String address;
  final String role; // 'user' atau 'admin'
  final DateTime createdAt;
  final DateTime updatedAt;

  UserModel({
    required this.uid,
    required this.name,
    required this.email,
    required this.phone,
    required this.address,
    required this.role,
    required this.createdAt,
    required this.updatedAt,
  });

  // Membuat UserModel dari data Firebase Firestore
factory UserModel.fromMap(Map<String, dynamic> map, String documentId) {
  return UserModel(
    uid: documentId,
    name: map['name'] ?? '',
    email: map['email'] ?? '',
    phone: map['phone'] ?? '',
    address: map['address'] ?? '',
    role: map['role'] ?? 'user',
    createdAt: map['createdAt'] != null
        ? (map['createdAt'] as Timestamp).toDate()
        : DateTime.now(),
    updatedAt: map['updatedAt'] != null
        ? (map['updatedAt'] as Timestamp).toDate()
        : DateTime.now(),
  );
}

factory UserModel.fromDocument(DocumentSnapshot doc) {
  final data = doc.data() as Map<String, dynamic>;
  return UserModel.fromMap(data, doc.id);
}



  // Mengubah UserModel menjadi Map untuk Firebase Firestore
Map<String, dynamic> toMap() {
  return {
    'name': name,
    'email': email,
    'phone': phone,
    'address': address,
    'role': role,
    'createdAt': Timestamp.fromDate(createdAt),
    'updatedAt': Timestamp.fromDate(updatedAt),
  };
}

  // Membuat salinan dari UserModel dengan nilai yang diubah
  UserModel copyWith({
    String? name,
    String? email,
    String? phone,
    String? address,
    String? role,
    DateTime? updatedAt,
  }) {
    return UserModel(
      uid: this.uid,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      role: role ?? this.role,
      createdAt: this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}