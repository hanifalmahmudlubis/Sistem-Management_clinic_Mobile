import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/logic.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';
import '../appointments/appointment_tile.dart';
import '../appointments/booking_screen.dart';
import '../appointments/pending_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final repo = s.repo!;
    final now = DateTime.now();
    final today = dateKey(now);
    final t = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.clinic!.name),
            Text(longDate(now), style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null, // banyak FAB hidup bersamaan di IndexedStack
        onPressed: () => push(context, const BookingScreen()),
        icon: const Icon(Icons.add),
        label: const Text('Buat janji'),
      ),
      body: StreamView<List<Appointment>>(
        stream: () => repo.appointmentsOn(today),
        deps: [repo.clinicId, today],
        builder: (context, appts) {
          final active = appts.where((a) => ApptStatus.holdsSlot(a.status)).toList();
          final waiting = appts.where((a) => a.status == ApptStatus.checkedIn).length;
          final done = appts.where((a) => a.status == ApptStatus.completed).length;
          final queue = active.where((a) => a.status != ApptStatus.completed).toList();
          return ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text('Halo, ${s.user!.name} · ${Roles.labels[s.user!.role]}', style: t.textTheme.titleMedium),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.2,
                  children: [
                    StatCard(
                      icon: Icons.event_available,
                      label: 'Janji hari ini',
                      value: '${active.length}',
                      color: const Color(0xFF1D4ED8),
                    ),
                    StatCard(icon: Icons.groups_2_outlined, label: 'Sedang antre', value: '$waiting', color: const Color(0xFF7E22CE)),
                    StreamView<List<Appointment>>(
                      stream: repo.pendingAppointments,
                      deps: [repo.clinicId],
                      builder: (context, p) => StatCard(
                        icon: Icons.pending_actions,
                        label: 'Perlu konfirmasi',
                        value: '${p.length}',
                        color: const Color(0xFFB45309),
                        onTap: () => push(context, const PendingScreen()),
                      ),
                    ),
                    if (Roles.canBill(s.user!.role))
                      StreamView<int>(
                        stream: () => repo.revenueSince(DateTime(now.year, now.month, now.day)),
                        deps: [repo.clinicId, today],
                        builder: (context, total) => StatCard(
                          icon: Icons.payments_outlined,
                          label: 'Pendapatan hari ini',
                          value: rupiah(total),
                          color: const Color(0xFF047857),
                        ),
                      )
                    else
                      StatCard(icon: Icons.task_alt, label: 'Selesai diperiksa', value: '$done', color: const Color(0xFF047857)),
                  ],
                ),
              ),
              SectionTitle('Antrean hari ini', trailing: Text('$done selesai', style: t.textTheme.bodySmall)),
              if (queue.isEmpty)
                const EmptyView(
                  icon: Icons.event_busy_outlined,
                  title: 'Belum ada antrean',
                  message: 'Janji temu hari ini akan muncul di sini.',
                )
              else
                for (final a in queue)
                  Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: AppointmentTile(a, showDoctor: true)),
            ],
          );
        },
      ),
    );
  }
}
