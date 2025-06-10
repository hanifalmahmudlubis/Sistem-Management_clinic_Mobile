// lib/screens/admin/schedule_management_screen.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../../services/firestore_service.dart';
import '../../models/appointment_model.dart';

class ScheduleManagementScreen extends StatefulWidget {
  const ScheduleManagementScreen({super.key});

  @override
  _ScheduleManagementScreenState createState() => _ScheduleManagementScreenState();
}

class _ScheduleManagementScreenState extends State<ScheduleManagementScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  late Stream<List<AppointmentModel>> _pendingAppointmentsStream;

  @override
  void initState() {
    super.initState();
    _pendingAppointmentsStream = _firestoreService.getAllAppointments().map((appointments) =>
        appointments.where((appointment) => appointment.status == 'pending').toList());
  }

  Future<void> _confirmAppointment(String appointmentId) async {
    try {
      print('Attempting to confirm appointment ID: $appointmentId');
      final doc = await _firestoreService.appointmentsCollection.doc(appointmentId).get();
      if (!doc.exists) throw Exception('Appointment not found');
      
      await _firestoreService.appointmentsCollection.doc(appointmentId).update({
        'status': 'confirmed',
        'updatedAt': FieldValue.serverTimestamp(),
      });
      print('Appointment confirmed, ID: $appointmentId');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Janji temu berhasil dikonfirmasi')),
      );
      // Segarkan daftar
      setState(() {});
    } catch (e) {
      print('Error confirming appointment: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error confirming appointment: ${e.toString()}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Schedule Management'),
      ),
      body: StreamBuilder<List<AppointmentModel>>(
        stream: _pendingAppointmentsStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error loading appointments: ${snapshot.error}'));
          }
          final pendingAppointments = snapshot.data ?? [];
          if (pendingAppointments.isEmpty) {
            return const Center(child: Text('Tidak ada janji temu yang perlu dikonfirmasi'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16.0),
            itemCount: pendingAppointments.length,
            itemBuilder: (context, index) {
              final appointment = pendingAppointments[index];
              return Card(
                margin: const EdgeInsets.only(bottom: 16.0),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pasien: ${appointment.userName}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Dokter: ${appointment.doctorName}',
                        style: const TextStyle(fontSize: 16),
                      ),
                      Text(
                        'Waktu: ${DateFormat('EEEE, dd MMMM yyyy HH:mm').format(appointment.dateTime)}',
                        style: const TextStyle(fontSize: 16),
                      ),
                      const SizedBox(height: 8),
                      if (appointment.notes?.isNotEmpty ?? false)
                        Text(
                          'Catatan: ${appointment.notes}',
                          style: const TextStyle(fontSize: 14, color: Colors.grey),
                        ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () => _confirmAppointment(appointment.id),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text('DiKonfirmasi'),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}