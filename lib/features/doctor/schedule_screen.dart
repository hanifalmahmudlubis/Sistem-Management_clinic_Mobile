import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/doctor_repository.dart';
import '../../models/doctor_work.dart';
import '../clinic/partner_widgets.dart';

/// Jadwal praktik saya (hanya baca; klinik yang mengaturnya) dan cuti yang akan datang.
class DoctorScheduleScreen extends StatefulWidget {
  final DateTime Function()? clock;
  const DoctorScheduleScreen({super.key, this.clock});

  @override
  State<DoctorScheduleScreen> createState() => _DoctorScheduleScreenState();
}

class _DoctorScheduleScreenState extends State<DoctorScheduleScreen> {
  late Future<DoctorSchedule> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<DoctorSchedule> _load() async {
    final repo = context.read<DoctorRepository>();
    final me = await repo.me();
    return repo.schedule(me.id, wibDay((widget.clock ?? DateTime.now)()));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Jadwal')),
      body: SafeArea(
        child: FutureBuilder<DoctorSchedule>(
          future: _future,
          builder: (context, snap) => AsyncView<DoctorSchedule>(
            snapshot: snap,
            onRetry: () => setState(() {
              _future = _load();
            }),
            builder: (context, s) => PartnerList(
              children: [
                const Text('Jadwal diatur oleh klinik. Hubungi klinik untuk mengubahnya.'),
                const SizedBox(height: Gap.lg),
                for (var d = 1; d <= 7; d++)
                  ListTile(
                    key: Key('schedule_day_$d'),
                    minVerticalPadding: Gap.sm,
                    title: Text(dayNames[d - 1]),
                    subtitle: Text(
                      (s.sessions[d] ?? const []).isEmpty
                          ? 'Libur'
                          : [for (final r in s.sessions[d]!) r.label].join(', '),
                    ),
                  ),
                const SizedBox(height: Gap.xl),
                Text('Cuti yang akan datang', style: t.textTheme.titleMedium),
                const SizedBox(height: Gap.sm),
                if (s.timeOff.isEmpty) const Text('Tidak ada cuti terjadwal.'),
                for (final o in s.timeOff)
                  ListTile(
                    minVerticalPadding: Gap.sm,
                    leading: const Icon(Icons.event_busy_outlined),
                    title: Text(o.from == o.to ? formatDay(o.from) : '${formatDay(o.from)} sampai ${formatDay(o.to)}'),
                    subtitle: (o.note?.isNotEmpty ?? false) ? Text(o.note!) : null,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
