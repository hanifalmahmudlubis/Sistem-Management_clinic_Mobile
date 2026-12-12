import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/wib.dart';
import '../../models/review.dart';

/// Bintang tetap (hanya baca). Dibaca pembaca layar sebagai "Bintang 4 dari 5".
class StarsRow extends StatelessWidget {
  final int rating;
  final double size;
  const StarsRow(this.rating, {super.key, this.size = 18});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.secondary;
    return Semantics(
      label: 'Bintang $rating dari 5',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= 5; i++)
            Icon(i <= rating ? Icons.star_rounded : Icons.star_outline_rounded, size: size, color: color),
        ],
      ),
    );
  }
}

/// Pemilih bintang 1-5; tiap bintang berukuran sentuh 48dp.
class StarPicker extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const StarPicker({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.secondary;
    return Wrap(
      children: [
        for (var i = 1; i <= 5; i++)
          IconButton(
            key: Key('star-$i'),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            tooltip: '$i bintang',
            isSelected: i == value,
            onPressed: () => onChanged(i),
            icon: Icon(i <= value ? Icons.star_rounded : Icons.star_outline_rounded, color: color, size: 30),
          ),
      ],
    );
  }
}

/// Satu ulasan: bintang, nama samar, tanggal, isi, dan balasan klinik. [trailing] untuk aksi (mis. Laporkan).
class ReviewTile extends StatelessWidget {
  final Review review;
  final Widget? trailing;
  const ReviewTile({super.key, required this.review, this.trailing});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: Gap.md,
                    runSpacing: Gap.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StarsRow(review.rating),
                      Text(review.reviewerName, style: t.textTheme.titleSmall),
                    ],
                  ),
                ),
                ?trailing,
              ],
            ),
            Text(formatDay(review.postedOn), style: t.textTheme.bodySmall),
            if (review.body != null && review.body!.isNotEmpty) ...[
              const SizedBox(height: Gap.sm),
              Text(review.body!, style: t.textTheme.bodyMedium),
            ],
            if (review.reply != null) ...[
              const SizedBox(height: Gap.md),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: t.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(Gap.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Balasan klinik', style: t.textTheme.labelLarge),
                      Text(review.reply!, style: t.textTheme.bodyMedium),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
