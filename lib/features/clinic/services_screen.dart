import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../../data/clinic_repository.dart';
import '../../models/clinic_ops.dart';
import 'ops_widgets.dart';
import 'partner_widgets.dart';

/// Daftar layanan dan tarif klinik (dipakai untuk mengisi tagihan). Tidak dihapus, hanya dinonaktifkan.
class ServicesScreen extends StatefulWidget {
  const ServicesScreen({super.key});

  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  int _version = 0;
  bool _working = false;
  String? _clinicId;

  void _bump() => setState(() => _version++);

  Future<void> _edit(ServiceItem? item) async {
    final clinicId = _clinicId;
    if (clinicId == null) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _ServiceDialog(clinicId: clinicId, item: item),
    );
    if (saved == true && mounted) _bump();
  }

  Future<void> _toggle(ServiceItem s, bool active) async {
    if (_working) return;
    final repo = context.read<ClinicRepository>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _working = true);
    try {
      await repo.saveService(id: s.id, clinicId: _clinicId!, name: s.name, price: s.price, active: active);
      if (mounted) _bump();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(toAppException(e).message)));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PartnerScaffold(
      title: 'Layanan dan tarif',
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add_service'),
        onPressed: () => _edit(null),
        icon: const Icon(Icons.add),
        label: const Text('Tambah layanan'),
      ),
      body: ClinicData<List<ServiceItem>>(
        reloadKey: _version,
        load: (repo, clinic) {
          _clinicId = clinic.id;
          return repo.services(clinic.id);
        },
        isEmpty: (l) => l.isEmpty,
        emptyTitle: 'Belum ada layanan',
        emptyMessage: 'Tambahkan layanan dan tarifnya, mis. "Cabut gigi". Daftar ini membantu mengisi tagihan dengan cepat.',
        builder: (context, list, clinic, reload) => PartnerList(
          children: [
            for (final s in list)
              Card(
                key: Key('service_${s.id}'),
                margin: const EdgeInsets.only(bottom: Gap.md),
                child: Padding(
                  padding: const EdgeInsets.all(Gap.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.name, style: Theme.of(context).textTheme.titleMedium),
                      Text(formatRupiah(s.price)),
                      Row(
                        children: [
                          Expanded(child: Text(s.active ? 'Dipakai di tagihan' : 'Nonaktif')),
                          Switch(
                            key: Key('active_${s.id}'),
                            value: s.active,
                            onChanged: _working ? null : (v) => _toggle(s, v),
                          ),
                        ],
                      ),
                      TextButton(
                        key: Key('edit_${s.id}'),
                        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                        onPressed: () => _edit(s),
                        child: const Text('Ubah'),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ServiceDialog extends StatefulWidget {
  final String clinicId;
  final ServiceItem? item;
  const _ServiceDialog({required this.clinicId, this.item});

  @override
  State<_ServiceDialog> createState() => _ServiceDialogState();
}

class _ServiceDialogState extends State<_ServiceDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.item?.name ?? '');
  late final _price = TextEditingController(text: widget.item == null ? '' : '${widget.item!.price}');
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final repo = context.read<ClinicRepository>();
    setState(() => _error = null);
    try {
      await repo.saveService(
        id: widget.item?.id,
        clinicId: widget.clinicId,
        name: tidy(_name.text),
        price: parseMoney(_price.text)!,
        active: widget.item?.active ?? true,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = toAppException(e).message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.item == null ? 'Tambah layanan' : 'Ubah layanan'),
    content: SingleChildScrollView(
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              key: const Key('service_name'),
              controller: _name,
              maxLength: 100,
              decoration: const InputDecoration(labelText: 'Nama layanan'),
              validator: (v) => V.length(v, 'Nama layanan', 2, 100),
            ),
            TextFormField(
              key: const Key('service_price'),
              controller: _price,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Tarif (Rp)'),
              validator: V.money,
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: Gap.md),
                child: Text(_error!, key: const Key('service_error'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text('Batal'),
      ),
      SizedBox(width: 140, child: PrimaryButton(key: const Key('save_service'), label: 'Simpan', onPressed: _save)),
    ],
  );
}
