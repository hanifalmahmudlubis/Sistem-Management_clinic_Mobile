import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/patient_repository.dart';
import '../../models/invoice.dart';

/// Tagihan satu kunjungan (hanya baca). Pembayaran dicatat oleh klinik; aplikasi tidak memproses uang.
class InvoiceScreen extends StatefulWidget {
  final String appointmentId;
  const InvoiceScreen({super.key, required this.appointmentId});

  @override
  State<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends State<InvoiceScreen> {
  late Future<List<Invoice>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  // Daftar (kosong = belum ada tagihan) supaya AsyncView tidak mengira data kosong sebagai "masih memuat".
  Future<List<Invoice>> _load() async {
    final inv = await context.read<PatientRepository>().invoiceFor(widget.appointmentId);
    return [?inv];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tagihan')),
      body: SafeArea(
        child: FutureBuilder<List<Invoice>>(
          future: _future,
          builder: (context, snap) => AsyncView<List<Invoice>>(
            snapshot: snap,
            onRetry: () => setState(() {
              _future = _load();
            }),
            isEmpty: (l) => l.isEmpty,
            emptyTitle: 'Belum ada tagihan',
            emptyMessage: 'Klinik belum membuat tagihan untuk kunjungan ini.',
            builder: (context, l) => ContentWidth(child: _Body(inv: l.first)),
          ),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  final Invoice inv;
  const _Body({required this.inv});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final status = switch (inv.status) {
      'paid' => (label: 'Lunas', icon: Icons.check_circle_outline, tone: StatusTone.good),
      'void' => (label: 'Dibatalkan', icon: Icons.cancel_outlined, tone: StatusTone.warn),
      _ => (label: 'Belum dibayar', icon: Icons.hourglass_empty, tone: StatusTone.warn),
    };
    return ListView(
      padding: const EdgeInsets.all(Gap.lg),
      children: [
        Text(inv.number, style: t.textTheme.titleLarge),
        const SizedBox(height: Gap.sm),
        Align(alignment: Alignment.centerLeft, child: StatusLabel(label: status.label, icon: status.icon, tone: status.tone)),
        const SizedBox(height: Gap.lg),
        for (final i in inv.items)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text('${i.name} x${i.qty}')),
                const SizedBox(width: Gap.md),
                Flexible(child: Text(formatRupiah(i.subtotal), textAlign: TextAlign.right)),
              ],
            ),
          ),
        const Divider(),
        Row(
          children: [
            Expanded(child: Text('Total', style: t.textTheme.titleMedium)),
            Flexible(child: Text(formatRupiah(inv.total), key: const Key('invoice-total'), textAlign: TextAlign.right, style: t.textTheme.titleMedium)),
          ],
        ),
        const SizedBox(height: Gap.lg),
        if (inv.status == 'paid' && inv.paidAt != null)
          Text('Dibayar ${formatWibDate(inv.paidAt!)} lewat ${paymentMethodLabels[inv.method] ?? inv.method}.'),
        if (inv.status == 'void' && inv.voidReason != null) Text('Alasan: ${inv.voidReason}'),
        const SizedBox(height: Gap.md),
        Text('Pembayaran dilakukan langsung di klinik.', style: t.textTheme.bodySmall),
      ],
    );
  }
}
