import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/logic.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';
import 'invoice_detail_screen.dart';

/// Buat tagihan. Jika dari janji temu, tarif konsultasi dokter ditambahkan otomatis.
class InvoiceFormScreen extends StatefulWidget {
  const InvoiceFormScreen({super.key, required this.patientId, required this.patientName, this.appointment});
  final String patientId, patientName;
  final Appointment? appointment;

  @override
  State<InvoiceFormScreen> createState() => _InvoiceFormScreenState();
}

class _InvoiceFormScreenState extends State<InvoiceFormScreen> {
  final List<InvoiceItem> _items = [];

  @override
  void initState() {
    super.initState();
    final a = widget.appointment;
    if (a != null) {
      context.read<Session>().repo!.doctors().first.then((docs) {
        final d = docs.where((d) => d.id == a.doctorId).firstOrNull;
        if (mounted && d != null && d.fee > 0) setState(() => _items.insert(0, InvoiceItem(name: 'Konsultasi ${d.name}', price: d.fee)));
      });
    }
  }

  Future<void> _addFromServices() async {
    final repo = context.read<Session>().repo!;
    final picked = await showModalBottomSheet<ServiceItem>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => StreamView<List<ServiceItem>>(
        stream: repo.services,
        builder: (ctx, list) {
          final active = list.where((s) => s.active).toList();
          if (active.isEmpty) {
            return const EmptyView(
              icon: Icons.inventory_2_outlined,
              title: 'Belum ada layanan',
              message: 'Tambahkan di Lainnya → Layanan & Tarif',
            );
          }
          return ListView(
            children: [
              const ListTile(
                title: Text('Pilih layanan', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
              for (final s in active) ListTile(title: Text(s.name), trailing: Text(rupiah(s.price)), onTap: () => Navigator.pop(ctx, s)),
            ],
          );
        },
      ),
    );
    if (picked != null) setState(() => _items.add(InvoiceItem(name: picked.name, price: picked.price)));
  }

  Future<void> _addCustom() async {
    final name = TextEditingController(), price = TextEditingController();
    final key = GlobalKey<FormState>();
    final item = await showDialog<InvoiceItem>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Item lain'),
        content: Form(
          key: key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Nama item'),
                validator: (v) => V.required(v, 'Nama'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: price,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Harga (Rp)'),
                validator: V.money,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(
            onPressed: () {
              if (key.currentState!.validate()) Navigator.pop(ctx, InvoiceItem(name: name.text.trim(), price: parseMoney(price.text)));
            },
            child: const Text('Tambah'),
          ),
        ],
      ),
    );
    if (item != null) setState(() => _items.add(item));
  }

  void _setQty(int i, int qty) {
    if (qty < 1) {
      setState(() => _items.removeAt(i));
    } else {
      setState(() => _items[i] = InvoiceItem(name: _items[i].name, price: _items[i].price, qty: qty));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Tagihan Baru')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(leading: InitialsAvatar(widget.patientName), title: Text(widget.patientName), subtitle: const Text('Pasien')),
          ),
          const SectionTitle('Item', inset: false),
          if (_items.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('Belum ada item.')),
          for (var i = 0; i < _items.length; i++)
            Card(
              child: ListTile(
                title: Text(_items[i].name),
                subtitle: Text('${rupiah(_items[i].price)} × ${_items[i].qty} = ${rupiah(_items[i].subtotal)}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Kurangi',
                      onPressed: () => _setQty(i, _items[i].qty - 1),
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    Text('${_items[i].qty}'),
                    IconButton(
                      tooltip: 'Tambah',
                      onPressed: () => _setQty(i, _items[i].qty + 1),
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _addFromServices,
                  icon: const Icon(Icons.inventory_2_outlined),
                  label: const Text('Layanan'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(onPressed: _addCustom, icon: const Icon(Icons.add), label: const Text('Item lain')),
              ),
            ],
          ),
          const Divider(height: 32),
          Row(
            children: [
              Expanded(child: Text('Total', style: t.textTheme.titleLarge)),
              Text(
                rupiah(invoiceTotal(_items)),
                style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: t.colorScheme.primary),
              ),
            ],
          ),
          const SizedBox(height: 20),
          LoadingButton(
            label: 'Simpan tagihan',
            icon: Icons.receipt_long,
            onPressed: _items.isEmpty
                ? null
                : () async {
                    final repo = context.read<Session>().repo!;
                    final nav = Navigator.of(context);
                    String? id;
                    final ok = await runAction(context, () async {
                      id = await repo.createInvoice(
                        patientId: widget.patientId,
                        patientName: widget.patientName,
                        items: _items,
                        appointmentId: widget.appointment?.id,
                      );
                    }, success: 'Tagihan dibuat');
                    if (ok) nav.pushReplacement(MaterialPageRoute(builder: (_) => InvoiceDetailScreen(invoiceId: id!)));
                  },
          ),
        ],
      ),
    );
  }
}
