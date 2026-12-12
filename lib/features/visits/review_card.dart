import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../data/patient_repository.dart';
import '../../models/appointment.dart';
import '../../models/review.dart';
import '../auth/auth_widgets.dart';
import '../browse/review_widgets.dart';

/// Ulasan atas kunjungan yang selesai: formulir selama 30 hari (WIB) sesudah selesai, lalu ulasan saya.
class VisitReviewCard extends StatefulWidget {
  final Appointment appointment;
  final DateTime Function()? clock;
  const VisitReviewCard({super.key, required this.appointment, this.clock});

  @override
  State<VisitReviewCard> createState() => _VisitReviewCardState();
}

class _VisitReviewCardState extends State<VisitReviewCard> with SubmitMixin<VisitReviewCard> {
  late Future<MyReview?> _future;
  final _body = TextEditingController();
  int _rating = 0;

  @override
  void initState() {
    super.initState();
    _future = _find();
  }

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<MyReview?> _find() async {
    final mine = await context.read<PatientRepository>().myReviews();
    for (final r in mine) {
      if (r.appointmentId == widget.appointment.id) return r;
    }
    return null;
  }

  void _reload() {
    final next = _find();
    setState(() {
      _future = next;
    });
  }

  DateTime get _now => (widget.clock ?? DateTime.now)();

  Future<void> _send() => submit(() async {
    await context.read<PatientRepository>().addReview(widget.appointment.id, _rating, _body.text);
    if (mounted) _reload();
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: FutureBuilder<MyReview?>(
          future: _future,
          builder: (context, snap) {
            if (snap.hasError) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Ulasan', style: t.textTheme.titleMedium),
                  const Text('Gagal memuat ulasan Anda.'),
                  TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: _reload, child: const Text('Coba lagi')),
                ],
              );
            }
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator(semanticsLabel: 'Memuat'));
            }
            final mine = snap.data;
            if (mine != null) return _Mine(review: mine);
            if (!reviewWindowOpen(widget.appointment, _now)) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Ulasan', style: t.textTheme.titleMedium),
                  const Text('Waktu menulis ulasan sudah lewat (30 hari setelah kunjungan).', key: Key('review-closed')),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Beri ulasan', style: t.textTheme.titleMedium),
                const Text('Ulasan tampil dengan nama samar (mis. "S*** A***"). Jangan menulis keluhan atau data kesehatan.'),
                StarPicker(value: _rating, onChanged: busy ? (_) {} : (v) => setState(() => _rating = v)),
                TextField(
                  key: const Key('review-body'),
                  controller: _body,
                  maxLength: reviewMaxLength,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(labelText: 'Ulasan (boleh dikosongkan)', border: OutlineInputBorder()),
                ),
                ErrorText(error),
                FilledButton(
                  key: const Key('review-send'),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: _rating > 0 && !busy ? _send : null,
                  child: busy
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                      : const Text('Kirim ulasan'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Mine extends StatelessWidget {
  final MyReview review;
  const _Mine({required this.review});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(
      key: const Key('my-review'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Ulasan Anda', style: t.textTheme.titleMedium),
        StarsRow(review.rating, size: 22),
        if (review.body != null) Text(review.body!),
        if (review.hidden) const Text('Ulasan ini disembunyikan oleh admin dan tidak tampil di halaman klinik.', key: Key('review-hidden')),
        if (review.reply != null) ...[
          const SizedBox(height: Gap.sm),
          Text('Balasan klinik', style: t.textTheme.labelLarge),
          Text(review.reply!),
        ],
      ],
    );
  }
}
