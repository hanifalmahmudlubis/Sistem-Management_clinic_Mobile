// lib/models/doctor_model.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class DoctorModel {
  final String id;
  final String name;
  final String specialization;
  final String email;
  final String phone;
  final String bio;
  final Map<String, List<String>> schedule; // Map dari hari ke list jam
  final DateTime createdAt;
  final DateTime updatedAt;

  DoctorModel({
    required this.id,
    required this.name,
    required this.specialization,
    required this.email,
    required this.phone,
    required this.bio,
    required this.schedule,
    required this.createdAt,
    required this.updatedAt,
  });

  factory DoctorModel.fromMap(Map<String, dynamic> map, String documentId) {
    // Konversi map schedule ke format Map<String, List<String>>
    Map<String, List<String>> scheduleMap = {};
    if (map['schedule'] != null) {
      final schedule = map['schedule'] as Map<String, dynamic>;
      schedule.forEach((key, value) {
        if (value is List) {
          scheduleMap[key] = List<String>.from(value);
        }
      });
    }

    return DoctorModel(
      id: documentId,
      name: map['name'] ?? '',
      specialization: map['specialization'] ?? '',
      email: map['email'] ?? '',
      phone: map['phone'] ?? '',
      bio: map['bio'] ?? '',
      schedule: scheduleMap,
      createdAt: (map['createdAt'] as Timestamp).toDate(),
      updatedAt: (map['updatedAt'] as Timestamp).toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'specialization': specialization,
      'email': email,
      'phone': phone,
      'bio': bio,
      'schedule': schedule,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  DoctorModel copyWith({
    String? name,
    String? specialization,
    String? email,
    String? phone,
    String? bio,
    Map<String, List<String>>? schedule,
    DateTime? updatedAt,
  }) {
    return DoctorModel(
      id: id,
      name: name ?? this.name,
      specialization: specialization ?? this.specialization,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      bio: bio ?? this.bio,
      schedule: schedule ?? this.schedule,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
