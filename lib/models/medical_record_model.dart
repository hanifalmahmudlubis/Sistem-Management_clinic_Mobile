// lib/models/medical_record_model.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class MedicalRecordModel {
  final String id;
  final String patientId;
  final String patientName;
  final String doctorId;
  final String doctorName;
  final DateTime date;
  final String diagnosis;
  final String treatment;
  final List<String> medications;
  final String notes;
  final DateTime createdAt;

  MedicalRecordModel({
    required this.id,
    required this.patientId,
    required this.patientName,
    required this.doctorId,
    required this.doctorName,
    required this.date,
    required this.diagnosis,
    required this.treatment,
    required this.medications,
    required this.notes,
    required this.createdAt,
  });

  factory MedicalRecordModel.fromMap(Map<String, dynamic> map, String documentId) {
    return MedicalRecordModel(
      id: documentId,
      patientId: map['patientId'] ?? '',
      patientName: map['patientName'] ?? '',
      doctorId: map['doctorId'] ?? '',
      doctorName: map['doctorName'] ?? '',
      date: (map['date'] as Timestamp).toDate(),
      diagnosis: map['diagnosis'] ?? '',
      treatment: map['treatment'] ?? '',
      medications: List<String>.from(map['medications'] ?? []),
      notes: map['notes'] ?? '',
      createdAt: (map['createdAt'] as Timestamp).toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'patientId': patientId,
      'patientName': patientName,
      'doctorId': doctorId,
      'doctorName': doctorName,
      'date': date,
      'diagnosis': diagnosis,
      'treatment': treatment,
      'medications': medications,
      'notes': notes,
      'createdAt': createdAt,
    };
  }
}