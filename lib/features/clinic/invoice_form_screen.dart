import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/ops_logic.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/clinic_repository.dart';
import '../../models/clinic_ops.dart';
import '../../models/partner.dart';
import '../auth/auth_widgets.dart';
import 'ops_widgets.dart';
import 'partner_widgets.dart';

typedef _Data = ({List<ClinicAppointment> candidates, List<StaffDoctor> doctors, List<ServiceItem> services});

class _LineControllers {
  final name = TextEditingController();
  final price = TextEditingController();
  final qty = TextEditingController(text: '1');
  _LineControllers({String name = '', int? price}) {
    this.name.text = name;
    this.price.text = price == null ? '' : '$price';
  }

  void dispose() {
    name.dispose();
    price.dispose();
    qty.dispose();
  }

  DraftLine toLine() => DraftLine(
    name: name.text,
    // Isian yang tidak bisa dibaca menjadi -1/0 agar validasi menolaknya, bukan diam-diam menjadi 0.
    price: parseMoney(price.text) ?? -1,
    qty: int.tryParse(qty.text.trim()) ?? 0,
  );
}

/// Buat tagihan dari janji. Baris diisi dari tarif dokter dan daftar layanan, dan boleh diubah atau ditambah sendiri.
/// Total di sini hanya pratinjau; server menghitung total yang berlaku.
class InvoiceFormScreen extends StatefulWidget {
  final String? appointmentId;
  final DateTime Function()? clock;
  const InvoiceFormScreen({super.key, this.appointmentId, this.clock});

  @override
  State<InvoiceFormScreen> createState() => _InvoiceFormScreenState();
}

class _InvoiceFormScreenState extends State<InvoiceFormScreen> with SubmitMixin {
  ClinicAppointment? _appt;
  final _lines = <_LineControllers>[];
  bool _prefilled = false;

  @override
  void dispose() {
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  void _choose(ClinicAppointment a, List<StaffDoctor> doctors) {
    final doctor = doctors.where((d) => d.id == a.doctorId).firstOrNull;
    setState(() {
      _appt = a;
      for (final l in _lines) {
        l.dispose();
      }
      _lines.clear();
      if (doctor != null && doctor.fee > 0) {
        _lines.add(_LineControllers(name: 'Konsultasi ${doctor.name}', price: doctor.fee));
      }
      error = null;
    });
  }

  void _addLine({String name = '', int? price}) {
    if (_lines.length >= maxInvoiceLines) {
      setState(() => error = 'Maksimal $maxInvoiceLines baris.');
      return;
    }
    setState(() {
      _lines.add(_LineControllers(name: name, price: price));
      error = null;
    });
  }

  void _removeLine(int i) => setState(() => _lines.removeAt(i).dispose());

  List<DraftLine> get _draft => [for (final l in _lines) l.toLine()];

  int get _previewTotal => draftTotal([for (final l in _draft) if (l.price >= 0 && l.qty >= 1) l]);

  Future<void> _submit() async {
    final problem = validateDraft(_draft);
    if (problem != null) {
      setState(() => error = problem);
      return;
    }
    final repo = context.read<ClinicRepository>();
    final router = GoRouter.of(context);
    await submit(() async {
      final id = await repo.createInvoice(_appt!.id, _draft);
      if (!mounted) return;
      router.pushReplacement('/mitra/tagihan/$id');
    });
  }

  @override
  Widget build(BuildContext context) {
    final now = (widget.clock ?? DateTime.now)();
    return PartnerScaffold(
      title: 'Tagihan baru',
      body: ClinicData<_Data>(
        load: (repo, clinic) async => (
          candidates: await repo.invoiceCandidates(clinic.id, now: now),
          doctors: await repo.doctors(clinic.id),
          services: [for (final s in await repo.services(clinic.id)) if (s.active) s],
        ),
        builder: (context, data, clinic, reload) {
          // Janji dari alamat (`?janji=`) dipilih sekali.
          if (!_prefilled) {
            _prefilled = true;
            final wanted = data.candidates.where((a) => a.id == widget.appointmentId).firstOrNull;
            if (wanted != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _choose(wanted, data.doctors);
              });
            }
          }
          final appt = _appt;
          if (appt == null) return _picker(context, data, widget.appointmentId != null);
          return _form(context, data, appt);
        },
      ),
    );
  }

  Widget _picker(BuildContext context, _Data data, bool missing) {
    if (data.candidates.isEmpty) {
      return const MessageView(
        icon: Icons.receipt_long_outlined,
        title: 'Tidak ada janji yang bisa ditagih',
        message: 'Tagihan dibuat untuk janji yang sudah check-in, sedang diperiksa, atau selesai dan belum punya tagihan.',
      );
    }
    return PartnerList(
      children: [
        if (missing)
          const Padding(
            padding: EdgeInsets.only(bottom: Gap.md),
            child: Text('Janji itu sudah punya tagihan atau belum bisa ditagih. Pilih janji lain.'),
          ),
        Text('Pilih janji yang ditagih', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: Gap.sm),
        for (final a in data.candidates)
          Card(
            key: Key('candidate_${a.id}'),
            margin: const EdgeInsets.only(bottom: Gap.sm),
            child: ListTile(
              minVerticalPadding: Gap.md,
              title: Text(a.patientName),
              subtitle: Text('${a.doctorName} · ${formatWibDate(a.startsAt)} ${formatWibTime(a.startsAt)}'),
              onTap: () => _choose(a, data.doctors),
            ),
          ),
      ],
    );
  }

  Widget _form(BuildContext context, _Data data, ClinicAppointment appt) {
    final t = Theme.of(context);
    return PartnerList(
      children: [
        Text(appt.patientName, style: t.textTheme.titleLarge),
        Text('${appt.doctorName} · ${formatWibDate(appt.startsAt)}'),
        const SizedBox(height: Gap.lg),
        if (data.services.isNotEmpty) ...[
          Text('Tambah dari daftar layanan', style: t.textTheme.titleSmall),
          const SizedBox(height: Gap.sm),
          Wrap(
            spacing: Gap.sm,
            runSpacing: Gap.sm,
            children: [
              for (final s in data.services)
                ActionChip(
                  key: Key('service_${s.id}'),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  label: Text('${s.name} · ${formatRupiah(s.price)}'),
                  onPressed: () => _addLine(name: s.name, price: s.price),
                ),
            ],
          ),
          const SizedBox(height: Gap.lg),
        ],
        Text('Rincian', style: t.textTheme.titleSmall),
        const SizedBox(height: Gap.sm),
        if (_lines.isEmpty) const Text('Belum ada baris. Tambah dari layanan atau buat baris sendiri.'),
        for (var i = 0; i < _lines.length; i++) _lineRow(context, i),
        OutlinedButton.icon(
          key: const Key('add_line'),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: () => _addLine(),
          icon: const Icon(Icons.add),
          label: const Text('Tambah baris sendiri'),
        ),
        const SizedBox(height: Gap.lg),
        Text('Perkiraan total: ${formatRupiah(_previewTotal)}', key: const Key('preview_total'), style: t.textTheme.titleMedium),
        Text('Total akhir dihitung ulang oleh sistem saat tagihan dibuat.', style: t.textTheme.bodySmall),
        const SizedBox(height: Gap.lg),
        ErrorText(error),
        PrimaryButton(key: const Key('submit'), label: 'Buat tagihan', busy: busy, onPressed: _submit),
      ],
    );
  }

  Widget _lineRow(BuildContext context, int i) {
    final l = _lines[i];
    return Card(
      key: Key('line_$i'),
      margin: const EdgeInsets.only(bottom: Gap.sm),
      child: Padding(
        padding: const EdgeInsets.all(Gap.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: Key('line_name_$i'),
              controller: l.name,
              maxLength: 100,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Nama'),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    key: Key('line_price_$i'),
                    controller: l.price,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(labelText: 'Harga (Rp)'),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  flex: 2,
                  child: TextField(
                    key: Key('line_qty_$i'),
                    controller: l.qty,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(labelText: 'Jumlah'),
                  ),
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: Key('line_remove_$i'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => _removeLine(i),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Hapus baris'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
