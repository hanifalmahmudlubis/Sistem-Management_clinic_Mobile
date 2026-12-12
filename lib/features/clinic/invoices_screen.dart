import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/clinic_repository.dart';
import '../../models/invoice.dart';
import 'ops_widgets.dart';
import 'partner_widgets.dart';

StatusLabel invoiceStatusLabel(String status) => switch (status) {
  'paid' => const StatusLabel(label: 'Lunas', icon: Icons.check_circle_outline, tone: StatusTone.good),
  'void' => const StatusLabel(label: 'Dibatalkan', icon: Icons.block, tone: StatusTone.warn),
  _ => const StatusLabel(label: 'Belum lunas', icon: Icons.hourglass_top),
};

/// Tab Tagihan: catatan pembayaran di klinik (bukan pembayaran lewat aplikasi).
class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  int _version = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tagihan')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('new_invoice'),
        onPressed: () async {
          await context.push('/mitra/tagihan/baru');
          if (mounted) setState(() => _version++);
        },
        icon: const Icon(Icons.add),
        label: const Text('Tagihan baru'),
      ),
      body: SafeArea(
        child: ClinicData<List<Invoice>>(
          reloadKey: _version,
          load: (repo, clinic) => repo.invoices(clinic.id),
          isEmpty: (l) => l.isEmpty,
          emptyTitle: 'Belum ada tagihan',
          emptyMessage: 'Buat tagihan dari janji pasien yang sudah check-in. Pembayaran dicatat di sini, bukan lewat aplikasi.',
          builder: (context, list, clinic, reload) => PartnerList(
            children: [
              for (final i in list)
                Card(
                  key: Key('invoice_${i.id}'),
                  margin: const EdgeInsets.only(bottom: Gap.md),
                  child: InkWell(
                    onTap: () async {
                      await context.push('/mitra/tagihan/${i.id}');
                      reload();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(Gap.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(i.number, style: Theme.of(context).textTheme.titleMedium),
                          Text(i.patientName ?? ''),
                          Text('${formatRupiah(i.total)} · ${formatWibDate(i.createdAt)}'),
                          const SizedBox(height: Gap.sm),
                          invoiceStatusLabel(i.status),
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
}

/// Rincian tagihan: catat pembayaran atau batalkan dengan alasan.
class InvoiceDetailScreen extends StatefulWidget {
  final String id;
  const InvoiceDetailScreen({super.key, required this.id});

  @override
  State<InvoiceDetailScreen> createState() => _InvoiceDetailScreenState();
}

class _InvoiceDetailScreenState extends State<InvoiceDetailScreen> {
  int _version = 0;

  void _reload() => setState(() => _version++);

  Future<void> _pay() async {
    final repo = context.read<ClinicRepository>();
    final paid = await showDialog<bool>(
      context: context,
      builder: (context) => _PayDialog(onSubmit: (m) => repo.payInvoice(widget.id, m)),
    );
    if (paid == true && mounted) _reload();
  }

  Future<void> _void() async {
    final repo = context.read<ClinicRepository>();
    final done = await showReasonDialog(
      context,
      title: 'Batalkan tagihan?',
      hint: 'Tagihan yang dibatalkan tidak bisa dipulihkan, tetapi janjinya bisa ditagih ulang. Alasan tersimpan di tagihan.',
      confirmLabel: 'Batalkan tagihan',
      onSubmit: (reason) => repo.voidInvoice(widget.id, reason),
    );
    if (done == true && mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return PartnerScaffold(
      title: 'Rincian tagihan',
      body: ClinicData<Invoice>(
        reloadKey: _version,
        load: (repo, clinic) => repo.invoice(widget.id),
        builder: (context, i, clinic, reload) {
          final t = Theme.of(context);
          return PartnerList(
            children: [
              Text(i.number, style: t.textTheme.headlineSmall),
              Text(i.patientName ?? ''),
              const SizedBox(height: Gap.sm),
              Align(alignment: Alignment.centerLeft, child: invoiceStatusLabel(i.status)),
              const SizedBox(height: Gap.lg),
              for (final it in i.items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Gap.xs),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: Text('${it.name} (${it.qty} x ${formatRupiah(it.price)})')),
                      const SizedBox(width: Gap.sm),
                      Text(formatRupiah(it.subtotal)),
                    ],
                  ),
                ),
              const Divider(),
              Row(
                children: [
                  Expanded(child: Text('Total', style: t.textTheme.titleMedium)),
                  Text(formatRupiah(i.total), key: const Key('total'), style: t.textTheme.titleMedium),
                ],
              ),
              if (i.status == 'paid' && i.method != null)
                Padding(
                  padding: const EdgeInsets.only(top: Gap.md),
                  child: Text(
                    'Dibayar dengan ${paymentMethodLabels[i.method] ?? i.method}'
                    '${i.paidAt == null ? '' : ' pada ${formatWibDate(i.paidAt!)} ${formatWibTime(i.paidAt!)} WIB'}',
                  ),
                ),
              if (i.status == 'void' && i.voidReason != null) ReasonCard(title: 'Alasan pembatalan', reason: i.voidReason!),
              const SizedBox(height: Gap.xl),
              if (i.status == 'unpaid')
                FilledButton(
                  key: const Key('pay'),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: _pay,
                  child: const Text('Catat pembayaran'),
                ),
              if (i.status == 'unpaid' || i.status == 'paid') ...[
                const SizedBox(height: Gap.sm),
                OutlinedButton(
                  key: const Key('void'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: _void,
                  child: const Text('Batalkan tagihan'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _PayDialog extends StatefulWidget {
  final Future<void> Function(String method) onSubmit;
  const _PayDialog({required this.onSubmit});

  @override
  State<_PayDialog> createState() => _PayDialogState();
}

class _PayDialogState extends State<_PayDialog> {
  String? _method;
  String? _error;

  Future<void> _submit() async {
    if (_method == null) {
      setState(() => _error = 'Pilih metode pembayaran.');
      return;
    }
    setState(() => _error = null);
    try {
      await widget.onSubmit(_method!);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = toAppException(e).message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Catat pembayaran'),
    content: SingleChildScrollView(
      child: RadioGroup<String>(
        groupValue: _method,
        onChanged: (v) => setState(() => _method = v),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final e in paymentMethodLabels.entries)
              RadioListTile<String>(key: Key('method_${e.key}'), value: e.key, title: Text(e.value)),
            if (_error != null)
              Text(_error!, key: const Key('pay_error'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text('Kembali'),
      ),
      SizedBox(width: 160, child: PrimaryButton(key: const Key('pay_confirm'), label: 'Tandai lunas', onPressed: _submit)),
    ],
  );
}
