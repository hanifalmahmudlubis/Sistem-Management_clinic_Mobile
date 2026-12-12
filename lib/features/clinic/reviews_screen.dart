import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/catalog_repository.dart';
import '../../data/clinic_repository.dart';
import '../../models/review.dart';
import '../auth/auth_widgets.dart';
import '../browse/review_widgets.dart';

/// Lainnya > Ulasan pasien: klinik membaca ulasan dan membalas SEKALI per ulasan. Klinik tidak bisa mengubah,
/// menghapus, atau menyembunyikan ulasan (hanya admin yang menyembunyikan).
class ClinicReviewsScreen extends StatefulWidget {
  const ClinicReviewsScreen({super.key});

  @override
  State<ClinicReviewsScreen> createState() => _ClinicReviewsScreenState();
}

class _ClinicReviewsScreenState extends State<ClinicReviewsScreen> {
  final _items = <Review>[];
  String? _clinicId;
  bool _loading = false;
  bool _more = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool fromStart = false}) async {
    if (_loading) return;
    final clinics = context.read<ClinicRepository>();
    final catalog = context.read<CatalogRepository>();
    setState(() {
      _loading = true;
      _error = null;
      if (fromStart) {
        _items.clear();
        _more = true;
      }
    });
    try {
      _clinicId ??= (await clinics.myClinic())?.id;
      final id = _clinicId;
      if (id == null) throw businessError('not_found');
      final page = await catalog.reviews(id, offset: _items.length);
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

  Future<void> _reply(Review r) async {
    final sent = await showDialog<bool>(context: context, builder: (_) => _ReplyDialog(review: r));
    if (sent == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Balasan terkirim.')));
      _load(fromStart: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Ulasan pasien')),
      body: SafeArea(
        child: ContentWidth(
          child: ListView(
            padding: const EdgeInsets.all(Gap.lg),
            children: [
              Text('Balasan hanya bisa dikirim sekali dan tidak bisa diubah. Nama pasien disamarkan.', style: t.textTheme.bodyMedium),
              const SizedBox(height: Gap.md),
              if (_items.isEmpty && !_loading && _error == null) const Text('Belum ada ulasan.', key: Key('reviews-empty')),
              for (final r in _items) ...[
                ReviewTile(
                  review: r,
                  trailing: r.reply == null
                      ? TextButton(
                          key: Key('reply-${r.id}'),
                          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                          onPressed: () => _reply(r),
                          child: const Text('Balas'),
                        )
                      : null,
                ),
                const SizedBox(height: Gap.md),
              ],
              if (_loading) const Padding(padding: EdgeInsets.all(Gap.lg), child: Center(child: CircularProgressIndicator(semanticsLabel: 'Memuat'))),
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
          ),
        ),
      ),
    );
  }
}

class _ReplyDialog extends StatefulWidget {
  final Review review;
  const _ReplyDialog({required this.review});

  @override
  State<_ReplyDialog> createState() => _ReplyDialogState();
}

class _ReplyDialogState extends State<_ReplyDialog> with SubmitMixin<_ReplyDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _valid => _text.text.trim().isNotEmpty && _text.text.length <= reviewMaxLength;

  Future<void> _send() => submit(() async {
    await context.read<ClinicRepository>().replyReview(widget.review.id, _text.text);
    if (mounted) Navigator.pop(context, true);
  });

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Balas ulasan'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Balasan tampil publik dan tidak bisa diubah. Jangan menyebut data kesehatan pasien.'),
          const SizedBox(height: Gap.md),
          TextField(
            key: const Key('reply-text'),
            controller: _text,
            maxLength: reviewMaxLength,
            minLines: 3,
            maxLines: 6,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Balasan', border: OutlineInputBorder()),
          ),
          ErrorText(error),
        ],
      ),
    ),
    actions: [
      TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: busy ? null : () => Navigator.pop(context, false), child: const Text('Batal')),
      FilledButton(
        key: const Key('reply-send'),
        style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: _valid && !busy ? _send : null,
        child: const Text('Kirim balasan'),
      ),
    ],
  );
}
