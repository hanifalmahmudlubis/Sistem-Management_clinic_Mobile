import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/doctor_repository.dart';
import '../../models/doctor_work.dart';

/// Data pasien untuk dokter: nama, umur, jenis kelamin, alergi, dan keluhan. Hanya selama jendela akses terbuka;
/// sesudahnya server tidak memberi data dan layar ini tidak menampilkan apa pun selain pemberitahuan.
class DoctorPatientScreen extends StatefulWidget {
  final String id;
  final DateTime Function()? clock;
  const DoctorPatientScreen({super.key, required this.id, this.clock});

  @override
  State<DoctorPatientScreen> createState() => _DoctorPatientScreenState();
}

class _DoctorPatientScreenState extends State<DoctorPatientScreen> {
  late Future<PatientView> _future;

  DateTime get _now => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<PatientView> _load() => context.read<DoctorRepository>().patient(widget.id, _now);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Data pasien')),
      body: SafeArea(
        child: FutureBuilder<PatientView>(
          future: _future,
          builder: (context, snap) => AsyncView<PatientView>(
            snapshot: snap,
            onRetry: () => setState(() {
              _future = _load();
            }),
            builder: (context, v) => ContentWidth(
              child: _Body(view: v, now: _now),
            ),
          ),
        ),
      ),
    );
  }
}

String genderLabel(String? g) => switch (g) {
  'L' => 'Laki-laki',
  'P' => 'Perempuan',
  _ => 'Jenis kelamin belum diisi',
};

class _Body extends StatelessWidget {
  final PatientView view;
  final DateTime now;
  const _Body({required this.view, required this.now});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final a = view.appointment;
    final h = view.health;
    final age = ageYears(h?.birthDate, now);
    final allergies = h?.allergies?.trim() ?? '';
    return ListView(
      padding: const EdgeInsets.all(Gap.lg),
      children: [
        Text(a.patientName, style: t.textTheme.headlineSmall),
        if (a.queueNo != null) Text('Nomor antrean ${a.queueNo}'),
        const SizedBox(height: Gap.lg),
        if (!view.windowOpen)
          const MessageView(
            key: Key('patient_window_closed'),
            icon: Icons.lock_outline,
            title: 'Data pasien tidak tersedia',
            message:
                'Akses ke keluhan dan profil kesehatan hanya dibuka sampai 24 jam sesudah kunjungan selesai, '
                'dan ditutup bila janji dibatalkan.',
          )
        else ...[
          if (h == null)
            const Text('Pasien belum mengisi profil kesehatan.')
          else ...[
            Text(
              '${age == null ? 'Umur belum diisi' : '$age tahun'} · ${genderLabel(h.gender)}',
              key: const Key('patient_age'),
              style: t.textTheme.titleMedium,
            ),
            const SizedBox(height: Gap.lg),
            if (allergies.isNotEmpty)
              Card(
                key: const Key('patient_allergies'),
                color: t.colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(Gap.lg),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.warning_amber_rounded, color: t.colorScheme.onErrorContainer),
                      const SizedBox(width: Gap.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Alergi',
                              style: t.textTheme.titleSmall?.copyWith(color: t.colorScheme.onErrorContainer),
                            ),
                            Text(
                              allergies,
                              style: t.textTheme.bodyLarge?.copyWith(color: t.colorScheme.onErrorContainer),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              const Text('Tidak ada alergi yang dicatat.'),
          ],
          const SizedBox(height: Gap.lg),
          Text('Keluhan', style: t.textTheme.titleMedium),
          const SizedBox(height: Gap.xs),
          Text(
            (view.complaint?.trim().isNotEmpty ?? false) ? view.complaint! : 'Pasien tidak menulis keluhan.',
            key: const Key('patient_complaint'),
          ),
          if (a.status == 'in_progress') ...[
            const SizedBox(height: Gap.xl),
            FilledButton.icon(
              key: const Key('patient_open_record'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: () => context.push('/dokter/rekam/${a.id}'),
              icon: const Icon(Icons.edit_note),
              label: const Text('Isi rekam medis'),
            ),
          ],
        ],
      ],
    );
  }
}
