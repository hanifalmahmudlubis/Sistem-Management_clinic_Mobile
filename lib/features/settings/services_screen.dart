import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';

class ServicesScreen extends StatelessWidget {
  const ServicesScreen({super.key});

  Future<void> _edit(BuildContext context, [ServiceItem? item]) async {
    final repo = context.read<Session>().repo!;
    final name = TextEditingController(text: item?.name);
    final price = TextEditingController(text: item?.price.toString());
    var active = item?.active ?? true;
    final key = GlobalKey<FormState>();
    final result = await showDialog<ServiceItem>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(item == null ? 'Layanan baru' : 'Ubah layanan'),
          content: Form(
            key: key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Nama layanan'),
                  validator: (v) => V.required(v, 'Nama'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: price,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Harga (Rp)'),
                  validator: V.money,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Aktif'),
                  value: active,
                  onChanged: (v) => setLocal(() => active = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            FilledButton(
              onPressed: () {
                if (key.currentState!.validate()) {
                  Navigator.pop(
                    ctx,
                    ServiceItem(id: item?.id ?? '', name: name.text.trim(), price: parseMoney(price.text), active: active),
                  );
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    if (result != null && context.mounted) await runAction(context, () => repo.saveService(result), success: 'Layanan disimpan');
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<Session>().repo!;
    return Scaffold(
      appBar: AppBar(title: const Text('Layanan & Tarif')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null, // banyak FAB hidup bersamaan di IndexedStack
        onPressed: () => _edit(context),
        icon: const Icon(Icons.add),
        label: const Text('Layanan'),
      ),
      body: StreamView<List<ServiceItem>>(
        stream: repo.services,
        deps: [repo.clinicId],
        builder: (context, list) => list.isEmpty
            ? const EmptyView(icon: Icons.inventory_2_outlined, title: 'Belum ada layanan')
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final it = list[i];
                  return Card(
                    child: ListTile(
                      title: Text(it.name),
                      subtitle: Text(rupiah(it.price)),
                      onTap: () => _edit(context, it),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!it.active) const Pill(label: 'Nonaktif', color: Color(0xFF475569)),
                          IconButton(
                            tooltip: 'Hapus',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              if (await confirm(context, title: 'Hapus layanan?', message: it.name, ok: 'Hapus', danger: true) &&
                                  context.mounted) {
                                await runAction(context, () => repo.deleteService(it.id), success: 'Layanan dihapus');
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
