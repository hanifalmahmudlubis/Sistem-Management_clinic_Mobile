import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../core/wib.dart';
import '../../models/clinic_ops.dart';
import 'ops_widgets.dart';
import 'partner_widgets.dart';

/// Tab Hari ini: antrean per dokter, status, dan aksi harian.
class TodayScreen extends StatelessWidget {
  /// Hanya untuk tes; bawaannya waktu perangkat.
  final DateTime Function()? clock;
  const TodayScreen({super.key, this.clock});

  @override
  Widget build(BuildContext context) {
    final now = (clock ?? DateTime.now)();
    final today = wibDay(now);
    return Scaffold(
      appBar: AppBar(title: const Text('Hari ini')),
      body: SafeArea(
        child: ClinicData<List<ClinicAppointment>>(
          reloadKey: today,
          load: (repo, clinic) => repo.appointmentsOn(clinic.id, today),
          builder: (context, list, clinic, reload) {
            final byDoctor = <String, List<ClinicAppointment>>{};
            for (final a in list) {
              byDoctor.putIfAbsent(a.doctorName, () => []).add(a);
            }
            for (final l in byDoctor.values) {
              // Yang sudah punya nomor antrean berurutan menurut nomor; sisanya menurut jam.
              l.sort((a, b) {
                if (a.queueNo != null && b.queueNo != null) return a.queueNo!.compareTo(b.queueNo!);
                if (a.queueNo != null) return -1;
                if (b.queueNo != null) return 1;
                return a.startsAt.compareTo(b.startsAt);
              });
            }
            final t = Theme.of(context);
            return RefreshIndicator(
              onRefresh: () async => reload(),
              child: PartnerList(
                children: [
                  Text(formatWibDateLong(now), style: t.textTheme.titleMedium),
                  const SizedBox(height: Gap.md),
                  Wrap(
                    spacing: Gap.sm,
                    runSpacing: Gap.sm,
                    children: [
                      FilledButton.icon(
                        key: const Key('open_check_in'),
                        style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                        onPressed: () async {
                          await context.push('/mitra/check-in');
                          reload();
                        },
                        icon: const Icon(Icons.qr_code_scanner),
                        label: const Text('Check-in'),
                      ),
                      OutlinedButton.icon(
                        key: const Key('open_walk_in'),
                        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                        onPressed: () async {
                          await context.push('/mitra/pasien-langsung');
                          reload();
                        },
                        icon: const Icon(Icons.directions_walk),
                        label: const Text('Pasien langsung'),
                      ),
                      OutlinedButton.icon(
                        key: const Key('reload'),
                        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                        onPressed: reload,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Muat ulang'),
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.lg),
                  if (list.isEmpty)
                    const Padding(padding: EdgeInsets.symmetric(vertical: Gap.xl), child: Text('Belum ada janji hari ini.')),
                  for (final e in byDoctor.entries) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: Gap.sm, top: Gap.md),
                      child: Text(e.key, style: t.textTheme.titleMedium),
                    ),
                    for (final a in e.value) AppointmentCard(appointment: a, now: now, onChanged: reload),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
