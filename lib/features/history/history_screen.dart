import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/patient_repository.dart';
import '../../models/record.dart';

/// Isi tab Riwayat: rekam medis kunjungan yang sudah selesai (terbaru di atas).
class HistoryBody extends StatefulWidget {
  const HistoryBody({super.key});

  @override
  State<HistoryBody> createState() => _HistoryBodyState();
}

class _HistoryBodyState extends State<HistoryBody> {
  late Future<List<MedicalRecord>> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<PatientRepository>().myRecords();
  }

  void _reload() {
    final next = context.read<PatientRepository>().myRecords();
    setState(() {
      _future = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return FutureBuilder<List<MedicalRecord>>(
      future: _future,
      builder: (context, snap) => AsyncView<List<MedicalRecord>>(
        snapshot: snap,
        onRetry: _reload,
        isEmpty: (l) => l.isEmpty,
        emptyTitle: 'Belum ada riwayat kunjungan',
        emptyMessage: 'Rekam medis muncul di sini setelah dokter menyelesaikan kunjungan Anda.',
        builder: (context, list) => ContentWidth(
          child: ListView.separated(
            padding: const EdgeInsets.all(Gap.edge),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: Gap.md),
            itemBuilder: (context, i) {
              final r = list[i];
              return AppCard(
                onTap: () => context.push('/riwayat/${r.id}'),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InitialsTile(r.clinicName),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.clinicName, style: t.textTheme.titleMedium),
                          const SizedBox(height: Gap.xs),
                          IconText(Icons.person_outline, r.doctorName),
                          const SizedBox(height: Gap.xs),
                          IconText(Icons.event_outlined, formatWibDate(r.createdAt)),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: t.colorScheme.onSurfaceVariant),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
