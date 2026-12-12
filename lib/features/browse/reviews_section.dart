import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/catalog_repository.dart';
import '../../models/review.dart';
import 'report_sheet.dart';
import 'review_widgets.dart';

/// Bagian ulasan pada detail klinik: ringkasan nilai, daftar ulasan (nama samar), dan halaman berikutnya.
class ReviewsSection extends StatefulWidget {
  final String clinicId;
  final double ratingAvg;
  final int ratingCount;

  /// Aksi Laporkan per ulasan; dimatikan di layar klinik sendiri.
  final bool canReport;
  const ReviewsSection({super.key, required this.clinicId, required this.ratingAvg, required this.ratingCount, this.canReport = true});

  @override
  State<ReviewsSection> createState() => _ReviewsSectionState();
}

class _ReviewsSectionState extends State<ReviewsSection> {
  final _items = <Review>[];
  bool _loading = false;
  bool _more = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await context.read<CatalogRepository>().reviews(widget.clinicId, offset: _items.length);
      if (!mounted) return;
      setState(() {
        _items.addAll(page);
        _more = page.length >= reviewPageSize;
      });
    } catch (e) {
      if (mounted) setState(() => _error = toAppException(e).message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Ulasan pasien', style: t.textTheme.titleLarge),
        const SizedBox(height: Gap.sm),
        if (widget.ratingCount > 0)
          Row(
            key: const Key('rating-summary'),
            children: [
              const Icon(Icons.star_rounded),
              const SizedBox(width: Gap.xs),
              Flexible(child: Text('${formatRating(widget.ratingAvg)} dari 5 (${widget.ratingCount} ulasan)', style: t.textTheme.titleMedium)),
            ],
          ),
        const SizedBox(height: Gap.md),
        if (_items.isEmpty && !_loading && _error == null) Text('Belum ada ulasan.', key: const Key('reviews-empty'), style: t.textTheme.bodyMedium),
        for (final r in _items) ...[
          ReviewTile(
            review: r,
            trailing: widget.canReport
                ? IconButton(
                    key: Key('report-review-${r.id}'),
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    tooltip: 'Laporkan ulasan',
                    icon: const Icon(Icons.flag_outlined),
                    onPressed: () => startReport(context, reviewId: r.id),
                  )
                : null,
          ),
          const SizedBox(height: Gap.md),
        ],
        if (_loading) const Padding(padding: EdgeInsets.all(Gap.lg), child: Center(child: CircularProgressIndicator(semanticsLabel: 'Memuat ulasan'))),
        if (_error != null) ...[
          Text(_error!, style: TextStyle(color: t.colorScheme.error)),
          TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: _load, child: const Text('Coba lagi')),
        ],
        if (_more && !_loading && _error == null && _items.isNotEmpty)
          OutlinedButton(
            key: const Key('reviews-more'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: _load,
            child: const Text('Tampilkan ulasan lainnya'),
          ),
      ],
    );
  }
}
