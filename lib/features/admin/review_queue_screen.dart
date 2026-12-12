import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/admin_repository.dart';
import '../../models/admin.dart';

/// Tab Antrean: klinik yang baru diajukan, usulan perubahan data, dan dokter baru.
class ReviewQueueScreen extends StatefulWidget {
  const ReviewQueueScreen({super.key});

  @override
  State<ReviewQueueScreen> createState() => _ReviewQueueScreenState();
}

class _ReviewQueueScreenState extends State<ReviewQueueScreen> {
  late Future<AdminQueue> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<AdminRepository>().pending();
  }

  void _reload() {
    final next = context.read<AdminRepository>().pending();
    setState(() {
      _future = next;
    });
  }

  Future<void> _open(String path) async {
    final changed = await context.push<bool>(path);
    if (changed == true && mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Antrean pemeriksaan')),
    body: SafeArea(
      child: FutureBuilder<AdminQueue>(
        future: _future,
        builder: (context, snap) => AsyncView<AdminQueue>(
          snapshot: snap,
          onRetry: _reload,
          isEmpty: (q) => q.isEmpty,
          emptyTitle: 'Antrean kosong',
          emptyMessage: 'Tidak ada klinik, usulan perubahan, atau dokter yang menunggu pemeriksaan.',
          builder: (context, q) => RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ContentWidth(
              child: ListView(
                padding: const EdgeInsets.all(Gap.lg),
                children: [
                  if (q.clinics.isNotEmpty) _header(context, 'Klinik baru'),
                  for (final c in q.clinics)
                    ListTile(
                      title: Text(c.name),
                      subtitle: Text(c.district ?? ''),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _open('/admin/klinik/${c.id}'),
                    ),
                  if (q.changes.isNotEmpty) _header(context, 'Usulan perubahan data'),
                  for (final c in q.changes)
                    ListTile(
                      title: Text(c.clinicName),
                      subtitle: const Text('Usulan perubahan data'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _open('/admin/klinik/${c.clinicId}'),
                    ),
                  if (q.doctors.isNotEmpty) _header(context, 'Dokter baru'),
                  for (final d in q.doctors)
                    ListTile(
                      title: Text(d.name),
                      subtitle: Text(d.clinicName),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _open('/admin/dokter/${d.id}'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _header(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: Gap.md, bottom: Gap.xs),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );
}
