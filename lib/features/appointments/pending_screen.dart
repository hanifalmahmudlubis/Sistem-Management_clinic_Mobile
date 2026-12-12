import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';
import 'appointment_tile.dart';

/// Semua janji berstatus "Menunggu" lintas tanggal, untuk dikonfirmasi staf.
class PendingScreen extends StatelessWidget {
  const PendingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = context.read<Session>().repo!;
    return Scaffold(
      appBar: AppBar(title: const Text('Perlu konfirmasi')),
      body: StreamView<List<Appointment>>(
        stream: repo.pendingAppointments,
        builder: (context, list) => list.isEmpty
            ? const EmptyView(icon: Icons.task_alt, title: 'Semua sudah dikonfirmasi')
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) => AppointmentTile(list[i], showDate: true, showDoctor: true),
              ),
      ),
    );
  }
}
