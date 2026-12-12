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
    return Semantics(
      label: 'Nilai ${formatRating(avg)} dari $count ulasan',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.star_rounded, size: 20, color: AppColors.orange),
            const SizedBox(width: 2),
            Flexible(
              child: Text(
                '${formatRating(avg)} ($count ulasan)',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Buka/tutup hari ini. Teks "hari ini" sengaja dipertahankan: data ini jadwal harian, bukan status saat ini.
class OpenTodayLabel extends StatelessWidget {
  final bool open;
  const OpenTodayLabel({super.key, required this.open});

  @override
  Widget build(BuildContext context) => open
      ? const StatusPill(
          label: 'Buka hari ini',
          icon: Icons.check_circle_outline,
          tone: StatusTone.good,
        )
      : const StatusPill(
          label: 'Tutup hari ini',
          icon: Icons.remove_circle_outline,
        );
}

/// Lencana "Terverifikasi": latar hijau tentara penuh, teks putih.
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? AppColors.primaryDark : AppColors.forest;
    final fg = dark ? AppColors.onPrimaryDark : AppColors.onBrand;
    return DecoratedBox(
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.xs + 1),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.verified_outlined, size: 16, color: fg),
            const SizedBox(width: Gap.xs + 2),
            Flexible(
              child: Text(
                'Terverifikasi',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(color: fg, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ikon kecil "Terverifikasi" setelah nama klinik di kartu daftar.
class VerifiedIcon extends StatelessWidget {
  const VerifiedIcon({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: 'Terverifikasi',
      child: Icon(Icons.verified, size: 18, color: dark ? AppColors.primaryDark : AppColors.forest),
    );
  }
}

class ClinicCard extends StatelessWidget {
  final ClinicSummary clinic;
  const ClinicCard({super.key, required this.clinic});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return AppCard(
      onTap: () => context.push('/klinik/${clinic.id}'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InitialsTile(clinic.name),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Flexible(
                            child: Text(
                              clinic.name,
                              style: t.textTheme.titleMedium,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: Gap.xs),
                          const Padding(padding: EdgeInsets.only(top: 3), child: VerifiedIcon()),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: t.colorScheme.onSurfaceVariant),
                  ],
                ),
                const SizedBox(height: Gap.xs),
                Wrap(
                  spacing: Gap.md,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    IconText(Icons.place_outlined, clinic.district),
                    IconText(
                      Icons.local_hospital_outlined,
                      clinic.kind == 'utama' ? 'Klinik utama' : 'Klinik pratama',
                    ),
                  ],
                ),
                const SizedBox(height: Gap.md),
                Wrap(
                  spacing: Gap.sm,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OpenTodayLabel(open: clinic.openToday),
                    RatingLabel(avg: clinic.ratingAvg, count: clinic.ratingCount),
                  ],
                ),
              ],
            ),
          ),
        ],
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
    return AppCard(
      onTap: () => context.push('/direktori/${clinic.id}'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InitialsTile(clinic.name),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        clinic.name,
                        style: t.textTheme.titleMedium,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Icon(Icons.chevron_right, color: t.colorScheme.onSurfaceVariant),
                  ],
                ),
                if (clinic.district != null) ...[
                  const SizedBox(height: Gap.xs),
                  IconText(Icons.place_outlined, clinic.district!),
                ],
                const SizedBox(height: Gap.md),
                const StatusPill(label: 'Belum bergabung', icon: Icons.info_outline),
              ],
            ),
          ),
        ],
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
