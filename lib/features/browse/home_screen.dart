import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/catalog_repository.dart';
import '../../models/clinic.dart';
import '../../state/booking_draft.dart';
import '../../state/session.dart';
import '../booking/booking_screen.dart' show bookingLocation;
import 'clinic_widgets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<Specialty>> _specialties;
  late Future<List<ClinicSummary>> _clinics;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final repo = context.read<CatalogRepository>();
    _specialties = repo.specialties().catchError((_) => <Specialty>[]);
    _clinics = repo.search(const ClinicFilter(sort: 'rating'));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final guest = context.watch<Session>().stage == SessionStage.guest;
    return Scaffold(
      appBar: AppBar(
        title: const Text('KlinikKu'),
        actions: [
          if (guest)
            TextButton(
              onPressed: () => context.go('/masuk'),
              child: const Text('Masuk'),
            ),
          const SizedBox(width: Gap.sm),
        ],
      ),
      body: SafeArea(
        child: ContentWidth(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, Gap.xxl),
            children: [
              const _ResumeBooking(),
              Text(
                'Cari klinik di Medan, tanpa antre di loket.',
                style: t.textTheme.headlineMedium,
              ),
              const SizedBox(height: Gap.lg),
              _SearchEntry(onTap: () => context.push('/cari')),
              const SizedBox(height: Gap.lg),
              FutureBuilder<List<Specialty>>(
                future: _specialties,
                builder: (context, snap) => Wrap(
                  spacing: Gap.sm,
                  runSpacing: Gap.sm,
                  children: [
                    for (final s in snap.data ?? const <Specialty>[])
                      ActionChip(
                        label: Text(s.name),
                        onPressed: () =>
                            context.push('/cari?spesialis=${s.id}'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: Gap.xl),
              Text(
                'Klinik dengan nilai terbaik',
                style: t.textTheme.titleLarge,
              ),
              const SizedBox(height: Gap.md),
              FutureBuilder<List<ClinicSummary>>(
                future: _clinics,
                builder: (context, snap) => AsyncView<List<ClinicSummary>>(
                  snapshot: snap,
                  onRetry: () => setState(_load),
                  isEmpty: (l) => l.isEmpty,
                  emptyTitle: 'Belum ada klinik',
                  emptyMessage:
                      'Klinik yang sudah terverifikasi akan tampil di sini.',
                  builder: (context, list) => Column(
                    children: [
                      for (final c in list) ...[
                        ClinicCard(clinic: c),
                        const SizedBox(height: Gap.md),
                      ],
                      TextButton(
                        onPressed: () => context.push('/cari'),
                        child: const Text('Lihat semua klinik'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchEntry extends StatelessWidget {
  final VoidCallback onTap;
  const _SearchEntry({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: 'Cari klinik, dokter, atau spesialis',
      child: Material(
        color: s.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: s.outline),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
              child: Row(
                children: [
                  Icon(Icons.search, color: s.onSurfaceVariant),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: ExcludeSemantics(
                      child: Text(
                        'Klinik, dokter, atau spesialis',
                        style: TextStyle(color: s.onSurfaceVariant),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pilihan janji yang belum dikonfirmasi (mis. sesudah masuk lewat Google di web, yang memuat ulang aplikasi).
class _ResumeBooking extends StatelessWidget {
  const _ResumeBooking();

  @override
  Widget build(BuildContext context) {
    final draft = context.watch<BookingDraft>();
    final ready = context.watch<Session>().stage == SessionStage.ready;
    final starts = draft.startsAt;
    if (!ready || draft.doctorId == null || starts == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.lg),
      child: Card(
        child: ListTile(
          key: const Key('resume-booking'),
          contentPadding: const EdgeInsets.all(Gap.lg),
          leading: const Icon(Icons.event_available_outlined),
          title: const Text('Lanjutkan membuat janji'),
          subtitle: const Text('Pilihan jam Anda masih tersimpan.'),
          onTap: () => context.go(bookingLocation(doctorId: draft.doctorId!, date: draft.date, startsAt: starts, confirm: true)),
        ),
      ),
    );
  }
}
