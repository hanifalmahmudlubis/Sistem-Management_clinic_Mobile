import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/banner.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/catalog_repository.dart';
import '../../data/patient_repository.dart';
import '../../models/account.dart';
import '../../models/appointment.dart';
import '../../models/clinic.dart';
import '../../state/booking_draft.dart';
import '../../state/session.dart';
import '../booking/booking_screen.dart' show bookingLocation;
import '../visits/visit_widgets.dart';
import 'clinic_widgets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<Specialty>> _specialties;
  late Future<List<ClinicSummary>> _clinics;
  Future<Appointment?>? _next;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final repo = context.read<CatalogRepository>();
    _specialties = repo.specialties().catchError((_) => <Specialty>[]);
    _clinics = repo.search(const ClinicFilter(sort: 'rating'));
    _loadNext();
  }

  /// Janji berikutnya hanya untuk pasien yang sudah masuk; gagal memuat berarti tiket tidak tampil.
  void _loadNext() {
    final session = context.read<Session>();
    if (session.stage != SessionStage.ready || session.role != Role.user) {
      _next = null;
      return;
    }
    _next = context
        .read<PatientRepository>()
        .myAppointments()
        .then<Appointment?>((l) {
          final open = [
            for (final a in l)
              if (a.isOpen) a,
          ]..sort((x, y) => x.startsAt.compareTo(y.startsAt));
          return open.isEmpty ? null : open.first;
        })
        .catchError((_) => null);
  }

  String _greeting(Session session) {
    if (session.stage != SessionStage.ready) return 'Halo!';
    final name = (session.account?.fullName ?? '').trim();
    final first = name.isEmpty ? '' : name.split(RegExp(r'\s+')).first;
    return first.isEmpty ? 'Halo!' : 'Halo, $first!';
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final session = context.watch<Session>();
    final guest = session.stage == SessionStage.guest;
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.only(bottom: Gap.lg),
        children: [
          _Band(
            greeting: _greeting(session),
            guest: guest,
            onSearch: () => context.push('/cari'),
          ),
          ContentWidth(
            child: Column(
              children: [
                FutureBuilder<List<Specialty>>(
                  future: _specialties,
                  builder: (context, snap) => _SpecialtyGrid(specialties: snap.data ?? const <Specialty>[]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(Gap.edge, Gap.xl, Gap.edge, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _ResumeBooking(),
                      _nextOrBanner(),
                      SectionHeader(
                        'Klinik di Medan',
                        actionLabel: 'Lihat semua',
                        onAction: () => context.push('/cari'),
                      ),
                      const SizedBox(height: Gap.sm),
                      FutureBuilder<List<ClinicSummary>>(
                        future: _clinics,
                        builder: (context, snap) => AsyncView<List<ClinicSummary>>(
                          snapshot: snap,
                          onRetry: () => setState(_load),
                          isEmpty: (l) => l.isEmpty,
                          emptyTitle: 'Belum ada klinik',
                          emptyMessage: 'Klinik yang sudah terverifikasi akan tampil di sini.',
                          builder: (context, list) => Column(
                            children: [
                              for (final c in list) ...[
                                ClinicCard(clinic: c),
                                const SizedBox(height: Gap.md),
                              ],
                            ],
                          ),
                        ),
                      ),
                      Text(
                        'Urut dari nilai terbaik.',
                        style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Janji berikutnya sebagai tiket; tanpa janji (atau tamu) tampil banner ajakan mencari klinik.
  Widget _nextOrBanner() {
    Widget banner() => Padding(
      padding: const EdgeInsets.only(bottom: Gap.xl),
      child: PromoBanner(
        title: 'Berobat tanpa antre di loket',
        subtitle: 'Pilih dokter, ambil jam, datang sesuai jadwal.',
        actionLabel: 'Cari klinik',
        onAction: () => context.push('/cari'),
      ),
    );
    final next = _next;
    if (next == null) return banner();
    return FutureBuilder<Appointment?>(
      future: next,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const SizedBox.shrink();
        }
        final a = snap.data;
        if (a == null) return banner();
        return Padding(
          padding: const EdgeInsets.only(bottom: Gap.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionHeader('Janji berikutnya'),
              const SizedBox(height: Gap.sm),
              appointmentTicket(
                a,
                onTap: () async {
                  await context.push('/janji/${a.id}');
                  if (mounted) setState(_loadNext);
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Header hijau hutan (selebar layar): sapaan, judul "Kota Medan" dengan pin, tombol Masuk (tamu), kotak cari pil.
class _Band extends StatelessWidget {
  final String greeting;
  final bool guest;
  final VoidCallback onSearch;
  const _Band({required this.greeting, required this.guest, required this.onSearch});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.forest,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(Radii.header)),
      ),
      child: SafeArea(
        bottom: false,
        child: ContentWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Gap.edge, Gap.sm, Gap.edge, Gap.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        greeting,
                        style: t.textTheme.bodyLarge?.copyWith(color: AppColors.onBrand.withValues(alpha: 0.85)),
                      ),
                    ),
                    if (guest)
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: AppColors.onBrand),
                        onPressed: () => context.go('/masuk'),
                        child: const Text('Masuk'),
                      )
                    else
                      const SizedBox(height: 48),
                  ],
                ),
                Semantics(
                  button: true,
                  label: 'Kota Medan. Ketuk untuk mencari dan memilih kecamatan',
                  child: ExcludeSemantics(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(Radii.button),
                      onTap: onSearch,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text('Kota Medan', style: t.textTheme.headlineMedium?.copyWith(color: AppColors.onBrand)),
                            ),
                            const SizedBox(width: Gap.sm),
                            const Icon(Icons.place, color: AppColors.onBrand, size: 28),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: Gap.md),
                _SearchEntry(onTap: onSearch),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ikon spesialis, satu keluarga gaya (outlined, garis 2). Gigi digambar sendiri karena Material tidak punya ikon gigi.
Widget specialtyIcon(String name, Color color, {double size = 26}) {
  final n = name.toLowerCase();
  if (n.contains('gigi')) return ToothIcon(size: size, color: color);
  final icon = n.contains('anak')
      ? Icons.child_care_outlined
      : n.contains('kandungan') || n.contains('obgyn')
      ? Icons.pregnant_woman_outlined
      : n.contains('kulit')
      ? Icons.spa_outlined
      : n.contains('mata')
      ? Icons.visibility_outlined
      : n.contains('tht')
      ? Icons.hearing_outlined
      : n.contains('jantung')
      ? Icons.monitor_heart_outlined
      : n.contains('saraf')
      ? Icons.psychology_outlined
      : n.contains('dalam')
      ? Icons.healing_outlined
      : n.contains('umum')
      ? Icons.medical_services_outlined
      : Icons.local_hospital_outlined;
  return Icon(icon, size: size, color: color);
}

/// Grid tile spesialis (3 kolom; 2 kolom bila teks dibesarkan), tinggi seragam.
class _SpecialtyGrid extends StatelessWidget {
  final List<Specialty> specialties;
  const _SpecialtyGrid({required this.specialties});

  @override
  Widget build(BuildContext context) {
    if (specialties.isEmpty) return const SizedBox.shrink();
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final cols = scale > 1.3 ? 2 : 3;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.edge, Gap.xl, Gap.edge, 0),
      child: GridView(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          mainAxisSpacing: Gap.md,
          crossAxisSpacing: Gap.md,
          mainAxisExtent: 124 * scale.clamp(1.0, 2.0),
        ),
        children: [for (final s in specialties.take(6)) SpecialtyTile(specialty: s)],
      ),
    );
  }
}

/// Tile spesialis: ikon oranye dalam lingkaran oranye muda, label di bawah. Satu target ketuk.
class SpecialtyTile extends StatelessWidget {
  final Specialty specialty;
  const SpecialtyTile({super.key, required this.specialty});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    return Semantics(
      button: true,
      label: 'Spesialis ${specialty.name}',
      child: ExcludeSemantics(
        child: AppCard(
          padding: const EdgeInsets.fromLTRB(10, Gap.md, 10, Gap.md),
          onTap: () => context.push('/cari?spesialis=${specialty.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: t.colorScheme.secondaryContainer,
                  shape: BoxShape.circle,
                ),
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(child: specialtyIcon(specialty.name, dark ? AppColors.orangeDark : AppColors.orangeText)),
                ),
              ),
              const Spacer(),
              Text(
                specialty.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: t.textTheme.labelLarge?.copyWith(height: 1.25),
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
    return Semantics(
      container: true,
      button: true,
      label: 'Cari klinik, dokter, atau spesialis',
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
              child: Row(
                children: [
                  const Icon(Icons.search, color: AppColors.forest),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: ExcludeSemantics(
                      child: Text(
                        'Cari klinik, dokter, atau spesialis',
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.muted),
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
    if (!ready || draft.doctorId == null || starts == null) {
      return const SizedBox.shrink();
    }
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.lg),
      child: AppCard(
        key: const Key('resume-booking'),
        onTap: () => context.go(
          bookingLocation(doctorId: draft.doctorId!, date: draft.date, startsAt: starts, confirm: true),
        ),
        child: Row(
          children: [
            Icon(Icons.event_available_outlined, color: t.colorScheme.tertiary),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Lanjutkan membuat janji', style: t.textTheme.titleMedium),
                  const SizedBox(height: Gap.xs),
                  Text('Pilihan jam Anda masih tersimpan.', style: t.textTheme.bodyMedium),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: t.colorScheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
