import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/patient_repository.dart';
import '../../models/appointment.dart';
import 'visit_widgets.dart';

/// Isi tab Janji untuk pasien yang sudah masuk: janji berjalan lalu janji sebelumnya.
class VisitsBody extends StatefulWidget {
  const VisitsBody({super.key});

  @override
  State<VisitsBody> createState() => _VisitsBodyState();
}

class _VisitsBodyState extends State<VisitsBody> {
  late Future<List<Appointment>> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<PatientRepository>().myAppointments();
  }

  void _reload() {
    final next = context.read<PatientRepository>().myAppointments();
    setState(() {
      _future = next;
    });
  }

  Future<void> _open(Appointment a) async {
    await context.push('/janji/${a.id}');
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Appointment>>(
      future: _future,
      builder: (context, snap) => AsyncView<List<Appointment>>(
        snapshot: snap,
        onRetry: _reload,
        isEmpty: (l) => l.isEmpty,
        emptyTitle: 'Belum ada janji',
        emptyMessage: 'Cari klinik di Beranda untuk membuat janji pertama Anda.',
        builder: (context, list) {
          final open = [for (final a in list) if (a.isOpen) a]..sort((x, y) => x.startsAt.compareTo(y.startsAt));
          final past = [for (final a in list) if (!a.isOpen) a];
          return ContentWidth(
            child: RefreshIndicator(
              onRefresh: () async => _reload(),
              child: ListView(
                padding: const EdgeInsets.all(Gap.edge),
                children: [
                  const SectionHeader('Akan datang'),
                  const SizedBox(height: Gap.sm),
                  if (open.isEmpty) const InfoPanel('Tidak ada janji yang akan datang. Cari klinik di Beranda untuk membuat janji.', icon: Icons.event_outlined),
                  for (final a in open) ...[
                    AppointmentCard(a: a, onTap: () => _open(a)),
                    const SizedBox(height: Gap.md),
                  ],
                  if (past.isNotEmpty) ...[
                    const SizedBox(height: Gap.lg),
                    const SectionHeader('Sebelumnya'),
                    const SizedBox(height: Gap.sm),
                    for (final a in past) ...[
                      AppointmentCard(a: a, onTap: () => _open(a)),
                      const SizedBox(height: Gap.md),
                    ],
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
