import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/links.dart';
import '../../core/ops_logic.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/clinic.dart';

/// Atribusi wajib untuk data direktori dari OpenStreetMap.
class OsmAttribution extends StatelessWidget {
  const OsmAttribution({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Gap.md),
    child: Text(
      '© kontributor OpenStreetMap',
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

class RatingLabel extends StatelessWidget {
  final double avg;
  final int count;
  const RatingLabel({super.key, required this.avg, required this.count});

  @override
  Widget build(BuildContext context) {
    // Tanpa ulasan, tidak ada angka yang bisa dipercaya: tampilkan tidak sama sekali.
    if (count <= 0) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.star_rounded,
          size: 18,
          color: Theme.of(context).colorScheme.secondary,
        ),
        const SizedBox(width: 2),
        Flexible(
          child: Text(
            '${formatRating(avg)} ($count ulasan)',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ],
    );
  }
}

class OpenTodayLabel extends StatelessWidget {
  final bool open;
  const OpenTodayLabel({super.key, required this.open});

  @override
  Widget build(BuildContext context) => open
      ? const StatusLabel(
          label: 'Buka hari ini',
          icon: Icons.check_circle_outline,
          tone: StatusTone.good,
        )
      : const StatusLabel(
          label: 'Tutup hari ini',
          icon: Icons.remove_circle_outline,
        );
}

class ClinicCard extends StatelessWidget {
  final ClinicSummary clinic;
  const ClinicCard({super.key, required this.clinic});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/klinik/${clinic.id}'),
        child: Padding(
          padding: const EdgeInsets.all(Gap.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(clinic.name, style: t.textTheme.titleMedium),
              const SizedBox(height: Gap.xs),
              Text(
                '${clinic.district} · ${clinic.kind == 'utama' ? 'Klinik utama' : 'Klinik pratama'}',
                style: t.textTheme.bodyMedium?.copyWith(
                  color: t.colorScheme.onSurfaceVariant,
                ),
              ),
              if (clinic.specialties.isNotEmpty) ...[
                const SizedBox(height: Gap.xs),
                Text(
                  clinic.specialties.join(', '),
                  style: t.textTheme.bodyMedium,
                ),
              ],
              const SizedBox(height: Gap.md),
              Wrap(
                spacing: Gap.md,
                runSpacing: Gap.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OpenTodayLabel(open: clinic.openToday),
                  RatingLabel(avg: clinic.ratingAvg, count: clinic.ratingCount),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DirectoryCard extends StatelessWidget {
  final DirectoryClinic clinic;
  const DirectoryCard({super.key, required this.clinic});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/direktori/${clinic.id}'),
        child: Padding(
          padding: const EdgeInsets.all(Gap.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(clinic.name, style: t.textTheme.titleMedium),
              if (clinic.district != null) ...[
                const SizedBox(height: Gap.xs),
                Text(
                  clinic.district!,
                  style: t.textTheme.bodyMedium?.copyWith(
                    color: t.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: Gap.md),
              const StatusLabel(
                label: 'Belum bergabung',
                icon: Icons.info_outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tombol aksi kecil (telepon, peta) dengan tinggi sentuh 48dp.
class LinkActions extends StatelessWidget {
  final String? phone;
  final double? lat;
  final double? lng;

  /// Tambah tombol WhatsApp untuk [phone] (alamat dibangun dari angka saja, lihat [whatsAppUri]).
  final bool whatsApp;
  const LinkActions({super.key, this.phone, this.lat, this.lng, this.whatsApp = false});

  Future<void> _open(BuildContext context, Uri uri, String failMessage) async {
    final open = context.read<UrlOpener>();
    final messenger = ScaffoldMessenger.of(context);
    var ok = false;
    try {
      ok = await open(uri);
    } catch (_) {
      ok = false;
    }
    if (!ok && context.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(failMessage)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: Gap.sm,
      runSpacing: Gap.sm,
      children: [
        if (phone != null)
          OutlinedButton.icon(
            onPressed: () => _open(context, contactTelUri(phone) ?? telUri(phone!), 'Tidak bisa membuka telepon di perangkat ini.'),
            icon: const Icon(Icons.call_outlined),
            label: const Text('Telepon'),
          ),
        if (whatsApp && whatsAppUri(phone) != null)
          OutlinedButton.icon(
            onPressed: () => _open(context, whatsAppUri(phone)!, 'Tidak bisa membuka WhatsApp.'),
            icon: const Icon(Icons.chat_outlined),
            label: const Text('WhatsApp'),
          ),
        if (lat != null && lng != null)
          OutlinedButton.icon(
            onPressed: () => _open(context, mapUri(lat!, lng!), 'Tidak bisa membuka peta.'),
            icon: const Icon(Icons.map_outlined),
            label: const Text('Lihat peta'),
          ),
      ],
    );
  }
}
