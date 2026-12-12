import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/admin_repository.dart';
import '../../models/admin.dart';
import '../../models/partner.dart';
import '../clinic/partner_widgets.dart';

const _filters = [
  (key: 'all', label: 'Semua', status: null),
  (key: 'submitted', label: 'Menunggu', status: ClinicStatus.submitted),
  (key: 'approved', label: 'Disetujui', status: ClinicStatus.approved),
  (key: 'suspended', label: 'Dibekukan', status: ClinicStatus.suspended),
  (key: 'needs_revision', label: 'Perlu perbaikan', status: ClinicStatus.needsRevision),
  (key: 'rejected', label: 'Ditolak', status: ClinicStatus.rejected),
];

/// Tab Klinik: semua klinik yang sudah diajukan, dapat disaring menurut status.
class AdminClinicsScreen extends StatefulWidget {
  const AdminClinicsScreen({super.key});

  @override
  State<AdminClinicsScreen> createState() => _AdminClinicsScreenState();
}

class _AdminClinicsScreenState extends State<AdminClinicsScreen> {
  ClinicStatus? _status;
  late Future<List<ClinicSummary>> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<AdminRepository>().clinics();
  }

  void _load() {
    final next = context.read<AdminRepository>().clinics(status: _status);
    setState(() {
      _future = next;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Daftar klinik')),
    body: SafeArea(
      child: ContentWidth(
        child: Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.sm),
              child: Row(
                children: [
                  for (final f in _filters)
                    Padding(
                      padding: const EdgeInsets.only(right: Gap.sm),
                      child: ChoiceChip(
                        key: Key('filter_${f.key}'),
                        label: Text(f.label),
                        selected: _status == f.status,
                        onSelected: (_) {
                          _status = f.status;
                          _load();
                        },
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<List<ClinicSummary>>(
                future: _future,
                builder: (context, snap) => AsyncView<List<ClinicSummary>>(
                  snapshot: snap,
                  onRetry: _load,
                  isEmpty: (l) => l.isEmpty,
                  emptyTitle: 'Tidak ada klinik',
                  emptyMessage: 'Belum ada klinik dengan status ini.',
                  builder: (context, list) => ListView(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
                    children: [
                      for (final c in list)
                        ListTile(
                          title: Text(c.name),
                          // Status di bawah nama (bukan trailing) agar tidak menyempit pada layar kecil/teks besar.
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (c.district != null) Text(c.district!),
                              const SizedBox(height: Gap.xs),
                              clinicStatusLabel(c.status),
                            ],
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () async {
                            final changed = await context.push<bool>('/admin/klinik/${c.id}');
                            if (changed == true && mounted) _load();
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
