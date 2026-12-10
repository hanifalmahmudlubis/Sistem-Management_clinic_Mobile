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
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Metric(label: 'Janji hari ini', value: '${active.length}'),
                          ),
                          Expanded(
                            child: Metric(label: 'Antre', value: '$waiting'),
                          ),
                          Expanded(
                            child: Metric(label: 'Selesai', value: '$done'),
                          ),
                        ],
                      ),
                      if (Roles.canBill(s.user!.role)) ...[
                        const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider()),
                        StreamView<int>(
                          stream: () => repo.revenueSince(DateTime(now.year, now.month, now.day)),
                          deps: [repo.clinicId, today],
                          builder: (context, total) => Row(
                            children: [
                              Expanded(child: Text('Pendapatan hari ini', style: t.textTheme.bodyMedium)),
                              Text(rupiah(total), style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              // Muncul hanya bila ada pekerjaan: tidak menambah kebisingan saat kosong.
              StreamView<List<Appointment>>(
                stream: repo.pendingAppointments,
                deps: [repo.clinicId],
                builder: (context, p) => p.isEmpty
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Card(
                          color: const Color(0xFFB45309).withValues(alpha: 0.08),
                          child: ListTile(
                            leading: const Icon(Icons.pending_actions, color: Color(0xFFB45309)),
                            title: Text('${p.length} janji menunggu konfirmasi'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => push(context, const PendingScreen()),
                          ),
                        ),
                      ),
              ),
              const SectionTitle('Antrean hari ini', inset: false),
              if (queue.isEmpty)
                const EmptyView(
                  icon: Icons.event_busy_outlined,
                  title: 'Belum ada antrean',
                  message: 'Janji temu hari ini akan muncul di sini.',
                )
              else
                for (final a in queue) Padding(padding: const EdgeInsets.only(bottom: 8), child: AppointmentTile(a, showDoctor: true)),
            ],
          );
        },
      ),
    );
  }
}
