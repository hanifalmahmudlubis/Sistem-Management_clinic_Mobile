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

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 20, 20, 24),
              decoration: BoxDecoration(
                color: t.colorScheme.primary,
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Halo, ${s.user!.name.split(' ').first}', style: t.textTheme.titleMedium?.copyWith(color: t.colorScheme.onPrimary)),
                  const SizedBox(height: 4),
                  Text(
                    c.name,
                    style: t.textTheme.headlineSmall?.copyWith(color: t.colorScheme.onPrimary, fontWeight: FontWeight.w800),
                  ),
                  if (c.description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(c.description, style: TextStyle(color: t.colorScheme.onPrimary.withValues(alpha: 0.9))),
                  ],
                  const SizedBox(height: 16),
                  FilledButton.tonalIcon(
                    onPressed: () => push(context, const BookingScreen()),
                    icon: const Icon(Icons.event_available),
                    label: const Text('Buat janji temu'),
                  ),
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SectionTitle('Janji berikutnya')),
          SliverToBoxAdapter(
            child: StreamView<List<Appointment>>(
              stream: () => repo.appointmentsOfPatient(s.user!.uid),
              deps: [repo.clinicId, s.user!.uid],
              builder: (context, list) {
                final next =
                    list
                        .where((a) => a.date.compareTo(today) >= 0 && ApptStatus.holdsSlot(a.status) && a.status != ApptStatus.completed)
                        .toList()
                      ..sort((a, b) => a.start.compareTo(b.start));
                if (next.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Card(
                      child: ListTile(leading: Icon(Icons.event_busy_outlined), title: Text('Belum ada janji terjadwal')),
                    ),
                  );
                }
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: AppointmentTile(next.first, showDate: true, showPatient: false),
                );
              },
            ),
          ),
          const SliverToBoxAdapter(child: SectionTitle('Informasi klinik')),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      InfoRow(icon: Icons.location_on_outlined, label: 'Alamat', value: c.address),
                      InfoRow(icon: Icons.schedule, label: 'Jam operasional', value: c.openingHours),
                      InfoRow(icon: Icons.phone_outlined, label: 'Telepon', value: c.phone),
                      InfoRow(icon: Icons.mail_outline, label: 'Email', value: c.email),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SectionTitle('Dokter kami')),
          SliverToBoxAdapter(
            child: StreamView<List<Doctor>>(
              stream: () => repo.doctors(activeOnly: true),
              deps: [repo.clinicId],
              builder: (context, docs) => Column(
                children: [
                  if (docs.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Belum ada dokter.')),
                  for (final d in docs)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Card(
                        child: ListTile(
                          leading: InitialsAvatar(d.name),
                          title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text('${d.specialization}\n${d.scheduleSummary}'),
                          isThreeLine: true,
                          trailing: d.fee > 0 ? Text(rupiah(d.fee)) : null,
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
