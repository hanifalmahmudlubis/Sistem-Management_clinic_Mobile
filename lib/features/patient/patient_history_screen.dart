import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';
import '../billing/invoice_tile.dart';
import '../records/record_view.dart';

/// Rekam medis & tagihan milik pasien yang login (read-only).
class PatientHistoryScreen extends StatelessWidget {
  const PatientHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final repo = s.repo!;
    final uid = s.user!.uid;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Riwayat'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Rekam medis'),
              Tab(text: 'Tagihan'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            StreamView<List<MedicalRecord>>(
              stream: () => repo.recordsOfPatient(uid),
              deps: [repo.clinicId, uid],
              builder: (context, list) => list.isEmpty
                  ? const EmptyView(
                      icon: Icons.folder_open_outlined,
                      title: 'Belum ada rekam medis',
                      message: 'Hasil pemeriksaan dokter akan muncul di sini.',
                    )
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [for (final r in list) Padding(padding: const EdgeInsets.only(bottom: 10), child: RecordView(r))],
                    ),
            ),
            StreamView<List<Invoice>>(
              stream: () => repo.invoicesOfPatient(uid),
              deps: [repo.clinicId, uid],
              builder: (context, list) => list.isEmpty
                  ? const EmptyView(icon: Icons.receipt_long_outlined, title: 'Belum ada tagihan')
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [for (final i in list) Padding(padding: const EdgeInsets.only(bottom: 8), child: InvoiceTile(i))],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
