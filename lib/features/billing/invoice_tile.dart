import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import 'invoice_detail_screen.dart';

class InvoiceTile extends StatelessWidget {
  const InvoiceTile(this.inv, {super.key});
  final Invoice inv;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      onTap: () => push(context, InvoiceDetailScreen(invoiceId: inv.id)),
      leading: const Icon(Icons.receipt_long_outlined),
      title: Text(inv.patientName, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text('${inv.number}${inv.createdAt == null ? '' : ' · ${shortDate(inv.createdAt!)}'}'),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(rupiah(inv.total), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Pill(label: inv.isPaid ? 'Lunas' : 'Belum bayar', color: inv.isPaid ? const Color(0xFF047857) : const Color(0xFFB45309)),
        ],
      ),
    ),
  );
}
