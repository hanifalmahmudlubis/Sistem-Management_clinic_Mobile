import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/logic.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';
import '../appointments/appointment_tile.dart';
import '../appointments/booking_screen.dart';

class PatientHomeScreen extends StatelessWidget {
  const PatientHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final c = s.clinic!;
    final repo = s.repo!;
    final t = Theme.of(context);
    final today = dateKey(DateTime.now());
    final muted = t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant);

    return Scaffold(
      appBar: AppBar(title: Text(c.name)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text('Halo, ${s.user!.name.split(' ').first}', style: t.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
          if (c.description.isNotEmpty) Text(c.description, style: muted),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => push(context, const BookingScreen()),
            icon: const Icon(Icons.add),
            label: const Text('Buat janji temu'),
          ),
          const SectionTitle('Janji berikutnya', inset: false),
          StreamView<List<Appointment>>(
            stream: () => repo.appointmentsOfPatient(s.user!.uid),
            deps: [repo.clinicId, s.user!.uid],
            builder: (context, list) {
              final next =
                  list
                      .where((a) => a.date.compareTo(today) >= 0 && ApptStatus.holdsSlot(a.status) && a.status != ApptStatus.completed)
                      .toList()
                    ..sort((a, b) => a.start.compareTo(b.start));
              if (next.isEmpty) return Text('Belum ada janji terjadwal.', style: muted);
              return AppointmentTile(next.first, showDate: true, showPatient: false);
            },
          ),
          const SectionTitle('Klinik', inset: false),
          for (final (icon, value) in [
            (Icons.location_on_outlined, c.address),
            (Icons.schedule, c.openingHours),
            (Icons.phone_outlined, c.phone),
          ])
            if (value.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(icon, size: 18, color: t.colorScheme.onSurfaceVariant),
                    const SizedBox(width: 12),
                    Expanded(child: Text(value)),
                  ],
                ),
              ),
          const SectionTitle('Dokter', inset: false),
          StreamView<List<Doctor>>(
            stream: () => repo.doctors(activeOnly: true),
            deps: [repo.clinicId],
            builder: (context, docs) => docs.isEmpty
                ? Text('Belum ada dokter.', style: muted)
                : Card(
                    child: Column(
                      children: [
                        for (final (i, d) in docs.indexed) ...[
                          if (i > 0) const Divider(indent: 16, endIndent: 16),
                          ListTile(
                            leading: InitialsAvatar(d.name, radius: 20),
                            title: Text(d.name),
                            subtitle: Text(
                              '${d.specialization}${d.fee > 0 ? ' · ${rupiah(d.fee)}' : ''}\n${d.scheduleSummary}',
                              style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
