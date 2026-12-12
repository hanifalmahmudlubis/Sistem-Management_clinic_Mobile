import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/admin_repository.dart';
import '../../models/admin.dart';

/// Tab Ringkasan: hitungan sederhana.
class OverviewScreen extends StatefulWidget {
  const OverviewScreen({super.key});

  @override
  State<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends State<OverviewScreen> {
  late Future<AdminOverview> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<AdminRepository>().overview();
  }

  void _reload() {
    final next = context.read<AdminRepository>().overview();
    setState(() {
      _future = next;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Panel admin')),
    body: SafeArea(
      child: FutureBuilder<AdminOverview>(
        future: _future,
        builder: (context, snap) => AsyncView<AdminOverview>(
          snapshot: snap,
          onRetry: _reload,
          builder: (context, o) => RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ContentWidth(
              child: ListView(
                padding: const EdgeInsets.all(Gap.lg),
                children: [
                  _Count(keyName: 'count_waiting', label: 'Menunggu pemeriksaan', value: o.waiting, icon: Icons.hourglass_top),
                  _Count(keyName: 'count_approved', label: 'Disetujui', value: o.approved, icon: Icons.verified_outlined),
                  _Count(keyName: 'count_suspended', label: 'Dibekukan', value: o.suspended, icon: Icons.pause_circle_outline),
                  _Count(keyName: 'count_reports', label: 'Laporan terbuka', value: o.openReports, icon: Icons.flag_outlined, onTap: () => context.go('/admin/laporan')),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Count extends StatelessWidget {
  final String keyName;
  final String label;
  final int value;
  final IconData icon;
  final VoidCallback? onTap;
  const _Count({required this.keyName, required this.label, required this.value, required this.icon, this.onTap});

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: Gap.md),
    child: ListTile(
      onTap: onTap,
      leading: Icon(icon),
      title: Text(label),
      trailing: Text('$value', key: Key(keyName), style: Theme.of(context).textTheme.headlineSmall),
    ),
  );
}
