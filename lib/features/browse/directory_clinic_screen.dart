import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/catalog_repository.dart';
import '../../models/clinic.dart';
import '../../state/session.dart';
import 'clinic_widgets.dart';

/// Klinik dari direktori OSM: belum bergabung, jadi tidak ada tombol "Buat janji".
class DirectoryClinicScreen extends StatefulWidget {
  final String id;
  const DirectoryClinicScreen({super.key, required this.id});

  @override
  State<DirectoryClinicScreen> createState() => _DirectoryClinicScreenState();
}

class _DirectoryClinicScreenState extends State<DirectoryClinicScreen> {
  late Future<DirectoryClinic> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<CatalogRepository>().directoryClinic(widget.id);
  }

  void _reload() {
    final next = context.read<CatalogRepository>().directoryClinic(widget.id);
    setState(() {
      _future = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Detail klinik')),
      body: SafeArea(
        child: FutureBuilder<DirectoryClinic>(
          future: _future,
          builder: (context, snap) => AsyncView<DirectoryClinic>(
            snapshot: snap,
            onRetry: _reload,
            builder: (context, c) => ContentWidth(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  Gap.lg,
                  Gap.sm,
                  Gap.lg,
                  Gap.xxl,
                ),
                children: [
                  AppCard(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InitialsTile(c.name, size: 56),
                        const SizedBox(width: Gap.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(c.name, style: t.textTheme.titleLarge),
                              if (c.district != null) ...[
                                const SizedBox(height: Gap.xs),
                                IconText(Icons.place_outlined, c.district!),
                              ],
                              const SizedBox(height: Gap.md),
                              const StatusPill(
                                label: 'Belum bergabung',
                                icon: Icons.info_outline,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Gap.lg),
                  const InfoPanel(
                    'Klinik ini belum bergabung di KlinikKu, jadi janji temu belum bisa dibuat di sini.',
                  ),
                  const SizedBox(height: Gap.lg),
                  LinkActions(lat: c.lat, lng: c.lng),
                  const SizedBox(height: Gap.xl),
                  FilledButton(
                    // Mitra yang sudah masuk langsung memulai pendaftaran dengan nama dari direktori.
                    onPressed: () => context.push(
                      context.read<Session>().stage == SessionStage.ready
                          ? Uri(path: '/mitra/mulai', queryParameters: {'direktori': c.id}).toString()
                          : '/mitra/daftar',
                    ),
                    child: const Text('Ini klinik saya? Daftarkan'),
                  ),
                  const OsmAttribution(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
