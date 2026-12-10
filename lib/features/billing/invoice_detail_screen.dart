import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/logic.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';

class InvoiceDetailScreen extends StatelessWidget {
  const InvoiceDetailScreen({super.key, required this.invoiceId});
  final String invoiceId;

  Future<void> _pay(BuildContext context, Invoice inv) async {
    final repo = context.read<Session>().repo!;
    final method = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            title: Text('Bayar ${rupiah(inv.total)}', style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Pilih metode pembayaran'),
          ),
          for (final m in paymentMethods.entries)
            ListTile(leading: const Icon(Icons.payments_outlined), title: Text(m.value), onTap: () => Navigator.pop(ctx, m.key)),
        ],
      ),
    );
    if (method != null && context.mounted) await runAction(context, () => repo.payInvoice(inv.id, method), success: 'Pembayaran dicatat');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final clinic = s.clinic!;
    return Scaffold(
      appBar: AppBar(title: const Text('Tagihan')),
      body: StreamView<Invoice?>(
        stream: () => s.repo!.invoice(invoiceId),
        deps: [invoiceId],
        builder: (context, inv) {
          if (inv == null) return const EmptyView(icon: Icons.search_off, title: 'Tagihan tidak ditemukan');
          final t = Theme.of(context);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(clinic.name, style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                      if (clinic.address.isNotEmpty) Text(clinic.address, style: t.textTheme.bodySmall),
                      const Divider(height: 24),
                      Row(
                        children: [
                          Expanded(child: Text(inv.number, style: t.textTheme.titleMedium)),
                          Pill(
                            label: inv.isPaid ? 'Lunas' : 'Belum bayar',
                            color: inv.isPaid ? const Color(0xFF047857) : const Color(0xFFB45309),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('Pasien: ${inv.patientName}'),
                      if (inv.createdAt != null) Text('Tanggal: ${dateTime(inv.createdAt!)}'),
                      const Divider(height: 24),
                      for (final i in inv.items)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: Text('${i.name}\n${rupiah(i.price)} × ${i.qty}')),
                              Text(rupiah(i.subtotal)),
                            ],
                          ),
                        ),
                      const Divider(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: Text('Total', style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                          ),
                          Text(
                            rupiah(inv.total),
                            style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: t.colorScheme.primary),
                          ),
                        ],
                      ),
                      if (inv.isPaid) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Dibayar ${inv.paidAt == null ? '' : dateTime(inv.paidAt!)} via ${paymentMethods[inv.method] ?? inv.method ?? '-'}',
                          style: t.textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (!inv.isPaid && Roles.canBill(s.user!.role))
                LoadingButton(label: 'Catat pembayaran', icon: Icons.payments, onPressed: () => _pay(context, inv)),
            ],
          );
        },
      ),
    );
  }
}
