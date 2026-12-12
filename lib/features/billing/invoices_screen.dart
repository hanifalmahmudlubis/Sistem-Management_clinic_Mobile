import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';
import '../patients/patient_picker.dart';
import 'invoice_form_screen.dart';
import 'invoice_tile.dart';

class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  String? _status = Invoice.unpaid;

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<Session>().repo!;
    return Scaffold(
      appBar: AppBar(title: const Text('Tagihan')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null, // banyak FAB hidup bersamaan di IndexedStack
        onPressed: () async {
          final p = await pickPatient(context);
          if (p != null && context.mounted) push(context, InvoiceFormScreen(patientId: p.id, patientName: p.name));
        },
        icon: const Icon(Icons.add),
        label: const Text('Tagihan baru'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SegmentedButton<String?>(
              segments: const [
                ButtonSegment(value: Invoice.unpaid, label: Text('Belum bayar')),
                ButtonSegment(value: Invoice.paid, label: Text('Lunas')),
                ButtonSegment(value: null, label: Text('Semua')),
              ],
              selected: {_status},
              onSelectionChanged: (v) => setState(() => _status = v.first),
            ),
          ),
          Expanded(
            child: StreamView<List<Invoice>>(
              stream: () => repo.invoices(status: _status),
              deps: [repo.clinicId, _status],
              builder: (context, list) => list.isEmpty
                  ? const EmptyView(icon: Icons.receipt_long_outlined, title: 'Tidak ada tagihan')
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => InvoiceTile(list[i]),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
