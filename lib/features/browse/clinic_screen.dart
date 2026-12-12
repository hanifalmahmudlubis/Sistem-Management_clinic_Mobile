import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/catalog_repository.dart';
import '../../models/clinic.dart';
import '../../models/doctor.dart';
import '../booking/booking_screen.dart' show bookingLocation;
import 'clinic_widgets.dart';
import 'favorite_button.dart';
import 'report_sheet.dart';
import 'reviews_section.dart';

class ClinicScreen extends StatefulWidget {
  final String id;
  const ClinicScreen({super.key, required this.id});

  @override
  State<ClinicScreen> createState() => _ClinicScreenState();
}

class _ClinicScreenState extends State<ClinicScreen> {
  late Future<ClinicDetail> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<CatalogRepository>().clinic(widget.id);
  }

  void _reload() {
    final next = context.read<CatalogRepository>().clinic(widget.id);
    setState(() {
      _future = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Detail klinik'), actions: [FavoriteButton(clinicId: widget.id)]),
      body: SafeArea(
        child: FutureBuilder<ClinicDetail>(
          future: _future,
          builder: (context, snap) => AsyncView<ClinicDetail>(
            snapshot: snap,
            onRetry: _reload,
            builder: (context, c) =>
                ContentWidth(child: _ClinicBody(clinic: c)),
          ),
        ),
      ),
    );
  }
}

class _ClinicBody extends StatelessWidget {
  final ClinicDetail clinic;
  const _ClinicBody({required this.clinic});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final today = wibIsoWeekday(DateTime.now().toUtc());
    final todayRanges = clinic.openingHours.forDay(today);
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, Gap.xxl),
      children: [
        Text(clinic.name, style: t.textTheme.headlineSmall),
        const SizedBox(height: Gap.sm),
        Wrap(
          spacing: Gap.md,
          runSpacing: Gap.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OpenTodayLabel(open: todayRanges.isNotEmpty),
            RatingLabel(avg: clinic.ratingAvg, count: clinic.ratingCount),
          ],
        ),
        const SizedBox(height: Gap.lg),
        Text(
          '${clinic.address}, ${clinic.district}',
          style: t.textTheme.bodyLarge,
        ),
        const SizedBox(height: Gap.lg),
        LinkActions(phone: clinic.phone, lat: clinic.lat, lng: clinic.lng),
        if (clinic.description != null &&
            clinic.description!.trim().isNotEmpty) ...[
          const SizedBox(height: Gap.xl),
          Text(clinic.description!, style: t.textTheme.bodyLarge),
        ],
        const SizedBox(height: Gap.xl),
        Text('Jam buka', style: t.textTheme.titleLarge),
        const SizedBox(height: Gap.sm),
        Table(
          // Kolom hari mengikuti lebar teks terpanjang, jadi tidak terpotong pada skala teks besar.
          columnWidths: const {
            0: IntrinsicColumnWidth(),
            1: FlexColumnWidth(),
          },
          children: [
            for (var d = 1; d <= 7; d++)
              _hoursRow(t, d, clinic.openingHours.forDay(d), d == today),
          ],
        ),
        const SizedBox(height: Gap.xl),
        Text('Dokter', style: t.textTheme.titleLarge),
        const SizedBox(height: Gap.md),
        if (clinic.doctors.isEmpty)
          Text('Belum ada dokter yang tampil.', style: t.textTheme.bodyMedium)
        else
          for (final d in clinic.doctors) ...[
            _DoctorCard(doctor: d),
            const SizedBox(height: Gap.md),
          ],
        const SizedBox(height: Gap.xl),
        ReviewsSection(clinicId: clinic.id, ratingAvg: clinic.ratingAvg, ratingCount: clinic.ratingCount),
        const SizedBox(height: Gap.lg),
        TextButton.icon(
          key: const Key('report-clinic'),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => startReport(context, clinicId: clinic.id),
          icon: const Icon(Icons.flag_outlined),
          label: const Text('Laporkan klinik ini'),
        ),
      ],
    );
  }
}

TableRow _hoursRow(ThemeData t, int day, List<TimeRange> ranges, bool isToday) {
  final style = t.textTheme.bodyMedium?.copyWith(
    fontWeight: isToday ? FontWeight.w800 : null,
  );
  return TableRow(
    children: [
      Padding(
        padding: const EdgeInsets.only(right: Gap.lg, top: 2, bottom: 2),
        child: Text(dayNames[day - 1], style: style),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text(
          ranges.isEmpty ? 'Tutup' : ranges.map((r) => r.label).join(', '),
          style: style,
        ),
      ),
    ],
  );
}

class _DoctorCard extends StatelessWidget {
  final Doctor doctor;
  const _DoctorCard({required this.doctor});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final byDay = <int, List<String>>{};
    for (final s in doctor.sessions) {
      (byDay[s.weekday] ??= []).add(s.range.label);
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(doctor.name, style: t.textTheme.titleMedium),
            Text(
              doctor.specialty,
              style: t.textTheme.bodyMedium?.copyWith(
                color: t.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: Gap.sm),
            Text(
              'Biaya ${formatRupiah(doctor.fee)}',
              style: t.textTheme.bodyMedium,
            ),
            if (byDay.isNotEmpty) ...[
              const SizedBox(height: Gap.sm),
              for (final e in byDay.entries)
                Text(
                  '${dayNames[e.key - 1]}  ${e.value.join(', ')}',
                  style: t.textTheme.bodyMedium,
                ),
            ],
            const SizedBox(height: Gap.md),
            FilledButton(
              onPressed: () => context.go(bookingLocation(doctorId: doctor.id)),
              child: const Text('Buat janji'),
            ),
          ],
        ),
      ),
    );
  }
}
