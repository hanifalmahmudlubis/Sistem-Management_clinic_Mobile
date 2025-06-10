// lib/services/firestore_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/user_model.dart';
import '../models/doctor_model.dart';
import '../models/appointment_model.dart';
import '../models/medical_record_model.dart';

class FirestoreService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Collections
  final CollectionReference usersCollection = FirebaseFirestore.instance.collection('users');
  final CollectionReference doctorsCollection = FirebaseFirestore.instance.collection('doctors');
  final CollectionReference appointmentsCollection =
      FirebaseFirestore.instance.collection('appointments');
  final CollectionReference medicalRecordsCollection =
      FirebaseFirestore.instance.collection('medical_records');

  // User Operations
  Future<void> updateUserData(UserModel user) async {
    try {
      await usersCollection.doc(user.uid).set({
        'name': user.name,
        'email': user.email,
        'phone': user.phone,
        'address': user.address,
        'role': user.role,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      print('Error updating user: $e');
      rethrow;
    }
  }

  Future<UserModel?> getUserById(String uid) async {
    try {
      DocumentSnapshot doc = await usersCollection.doc(uid).get();
      if (doc.exists) {
        return UserModel.fromMap(doc.data() as Map<String, dynamic>, doc.id);
      }
      return null;
    } catch (e) {
      print('Error getting user: $e');
      return null;
    }
  }

  Stream<List<UserModel>> getUsers() {
    return usersCollection
        .orderBy('name')
        .snapshots()
        .handleError((error) => print('Error fetching users: $error'))
        .map((snapshot) => snapshot.docs
            .map((doc) => UserModel.fromMap(doc.data() as Map<String, dynamic>, doc.id))
            .toList());
  }

  Stream<List<UserModel>> getPatients() {
    return usersCollection
        .where('role', isEqualTo: 'user')
        .orderBy('name')
        .snapshots()
        .handleError((error) => print('Error fetching patients: $error'))
        .map((snapshot) => snapshot.docs
            .map((doc) => UserModel.fromMap(doc.data() as Map<String, dynamic>, doc.id))
            .toList());
  }

  // Doctor Operations
  Future<void> addDoctor(DoctorModel doctor) async {
    try {
      await doctorsCollection.add({
        'name': doctor.name,
        'specialization': doctor.specialization,
        'email': doctor.email,
        'phone': doctor.phone,
        'bio': doctor.bio,
        'schedule': doctor.schedule,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      print('Error adding doctor: $e');
      rethrow;
    }
  }

  Future<void> updateDoctor(DoctorModel doctor) async {
    try {
      await doctorsCollection.doc(doctor.id).update({
        'name': doctor.name,
        'specialization': doctor.specialization,
        'email': doctor.email,
        'phone': doctor.phone,
        'bio': doctor.bio,
        'schedule': doctor.schedule,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      print('Error updating doctor: $e');
      rethrow;
    }
  }

  Future<void> deleteDoctor(String doctorId) async {
    try {
      await doctorsCollection.doc(doctorId).delete();
    } catch (e) {
      print('Error deleting doctor: $e');
      rethrow;
    }
  }

  Stream<List<DoctorModel>> getDoctors() {
    return doctorsCollection
        .orderBy('name')
        .snapshots()
        .handleError((error) => print('Error fetching doctors: $error'))
        .map((snapshot) => snapshot.docs
            .map((doc) => DoctorModel.fromMap(doc.data() as Map<String, dynamic>, doc.id))
            .toList());
  }

  // Appointment Operations
  Future<void> createAppointment(AppointmentModel appointment) async {
    try {
      await appointmentsCollection.add({
        'userId': appointment.userId,
        'userName': appointment.userName,
        'doctorId': appointment.doctorId,
        'doctorName': appointment.doctorName,
        'dateTime': appointment.dateTime,
        'status': appointment.status,
        'notes': appointment.notes,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      print('Error creating appointment: $e');
      rethrow;
    }
  }

  Future<void> updateAppointment(AppointmentModel appointment) async {
    try {
      await appointmentsCollection.doc(appointment.id).update({
        'userId': appointment.userId,
        'userName': appointment.userName,
        'doctorId': appointment.doctorId,
        'doctorName': appointment.doctorName,
        'dateTime': appointment.dateTime,
        'status': appointment.status,
        'notes': appointment.notes,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      print('Error updating appointment: $e');
      rethrow;
    }
  }

  Future<void> deleteAppointment(String appointmentId) async {
    try {
      await appointmentsCollection.doc(appointmentId).delete();
    } catch (e) {
      print('Error deleting appointment: $e');
      rethrow;
    }
  }

  Stream<List<AppointmentModel>> getAppointmentsByUser(String userId) {
    return appointmentsCollection
        .where('userId', isEqualTo: userId)
        .orderBy('dateTime', descending: true)
        .snapshots()
        .handleError((error) => print('Error fetching appointments: $error'))
        .map((snapshot) => snapshot.docs
            .map((doc) => AppointmentModel.fromMap(doc.data() as Map<String, dynamic>, doc.id))
            .toList());
  }

  Stream<List<AppointmentModel>> getAppointmentsByDoctor(String doctorId) {
    return appointmentsCollection
        .where('doctorId', isEqualTo: doctorId)
        .orderBy('dateTime')
        .snapshots()
        .handleError((error) => print('Error fetching appointments: $error'))
        .map((snapshot) => snapshot.docs
            .map((doc) => AppointmentModel.fromMap(doc.data() as Map<String, dynamic>, doc.id))
            .toList());
  }

  Stream<List<AppointmentModel>> getAllAppointments() {
    return appointmentsCollection
        .orderBy('dateTime', descending: true)
        .snapshots()
        .handleError((error) => print('Error fetching appointments: $error'))
        .map((snapshot) => snapshot.docs
            .map((doc) => AppointmentModel.fromMap(doc.data() as Map<String, dynamic>, doc.id))
            .toList());
  }

  // Medical Records Operations
  Future<void> addMedicalRecord(MedicalRecordModel record) async {
    try {
      await medicalRecordsCollection.add({
        'patientId': record.patientId,
        'doctorId': record.doctorId,
        'diagnosis': record.diagnosis,
        'treatment': record.treatment,
        'date': record.date,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      print('Error adding medical record: $e');
      rethrow;
    }
  }

  Stream<List<MedicalRecordModel>> getMedicalRecordsByPatient(String patientId) {
    return medicalRecordsCollection
        .where('patientId', isEqualTo: patientId)
        .orderBy('date', descending: true)
        .snapshots()
        .handleError((error) => print('Error fetching medical records: $error'))
        .map((snapshot) => snapshot.docs
            .map((doc) => MedicalRecordModel.fromMap(doc.data() as Map<String, dynamic>, doc.id))
            .toList());
  }

  // Dashboard Stats - Diperbarui untuk menghitung total pasien berdasarkan janji temu
  Future<Map<String, dynamic>> getDashboardStats() async {
    try {
      final DateTime now = DateTime.now();
      final DateTime today = DateTime(now.year, now.month, now.day);

      // Get unique userIds from appointments to count total patients
      final QuerySnapshot appointmentSnapshot = await appointmentsCollection.get();
      final Set<String> uniqueUserIds = appointmentSnapshot.docs
          .map((doc) => doc['userId'] as String)
          .toSet(); // Mengambil userId unik
      final int totalPatients = uniqueUserIds.length;

      // Get total doctors
      final QuerySnapshot doctorSnapshot = await doctorsCollection.get();

      // Get today's appointments
      final QuerySnapshot todayAppointments = await appointmentsCollection
          .where('dateTime', isGreaterThanOrEqualTo: today)
          .where('dateTime', isLessThan: today.add(const Duration(days: 1)))
          .get();

      // Get pending appointments
      final QuerySnapshot pendingAppointments = await appointmentsCollection
          .where('status', isEqualTo: 'pending')
          .get();

      return {
        'totalPatients': totalPatients,
        'totalDoctors': doctorSnapshot.docs.length,
        'todayAppointments': todayAppointments.docs.length,
        'pendingAppointments': pendingAppointments.docs.length,
      };
    } catch (e) {
      print('Error fetching dashboard stats: $e');
      return {
        'totalPatients': 0,
        'totalDoctors': 0,
        'todayAppointments': 0,
        'pendingAppointments': 0,
      };
    }
  }

  // Validasi email
  bool _isValidEmail(String email) {
    return RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(email);
  }
}