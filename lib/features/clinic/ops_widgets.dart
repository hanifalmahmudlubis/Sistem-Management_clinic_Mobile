import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/ops_logic.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/clinic_repository.dart';
import '../../models/clinic_ops.dart';
import '../../models/partner.dart';
import '../browse/clinic_widgets.dart' show LinkActions;
import 'partner_widgets.dart';

/// Memuat klinik milik akun ini, memastikan sudah disetujui (hanya itu yang boleh memakai fitur operasional),
/// lalu memuat data layar. Server tetap penjaga haknya; ini hanya agar layar tidak menampilkan galat mentah.
class ClinicData<T> extends StatefulWidget {
  final Future<T> Function(ClinicRepository repo, OwnClinic clinic) load;
  final Widget Function(BuildContext context, T data, OwnClinic clinic, VoidCallback reload) builder;
  final bool Function(T)? isEmpty;
  final String emptyTitle;
  final String emptyMessage;

  /// Data dimuat ulang bila nilai ini berubah (mis. tanggal yang dipilih).
  final Object? reloadKey;
  const ClinicData({
    super.key,
    required this.load,
    required this.builder,
    this.isEmpty,
    this.emptyTitle = 'Belum ada data',
    this.emptyMessage = '',
    this.reloadKey,
  });

  @override
  State<ClinicData<T>> createState() => _ClinicDataState<T>();
}

class _ClinicDataState<T> extends State<ClinicData<T>> {
  late Future<(OwnClinic, T)> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<(OwnClinic, T)> _load() async {
    final repo = context.read<ClinicRepository>();
    final c = await repo.myClinic();
    if (c == null || c.status != ClinicStatus.approved) throw const AppException('not_approved', _notApproved);
    return (c, await widget.load(repo, c));
  }

  @override
  void didUpdateWidget(ClinicData<T> old) {
    super.didUpdateWidget(old);
    if (old.reloadKey != widget.reloadKey) _reload();
  }

  void _reload() {
    final next = _load();
    setState(() {
      _future = next;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<(OwnClinic, T)>(
    future: _future,
    builder: (context, snap) {
      final err = snap.error;
      if (err is AppException && err.code == 'not_approved') {
        return MessageView(
          icon: Icons.lock_outline,
          title: 'Belum tersedia',
          message: err.message,
          actionLabel: 'Lihat status klinik',
          onAction: () => context.go('/mitra/status'),
        );
      }
      return AsyncView<(OwnClinic, T)>(
        snapshot: snap,
        onRetry: _reload,
        isEmpty: widget.isEmpty == null ? null : (d) => widget.isEmpty!(d.$2),
        emptyTitle: widget.emptyTitle,
        emptyMessage: widget.emptyMessage,
        builder: (context, d) => widget.builder(context, d.$2, d.$1, _reload),
      );
    },
  );
}

const _notApproved = 'Fitur ini tersedia setelah klinik disetujui admin. Lihat status pendaftaran, profil, dan dokter.';

StatusLabel appointmentStatusLabel(String status) => switch (status) {
  'confirmed' => const StatusLabel(label: 'Terjadwal', icon: Icons.event_available_outlined),
  'checked_in' => const StatusLabel(label: 'Menunggu giliran', icon: Icons.hourglass_top, tone: StatusTone.good),
  'in_progress' => const StatusLabel(label: 'Sedang diperiksa', icon: Icons.medical_services_outlined, tone: StatusTone.good),
  'completed' => const StatusLabel(label: 'Selesai', icon: Icons.check_circle_outline, tone: StatusTone.good),
  'cancelled' => const StatusLabel(label: 'Dibatalkan', icon: Icons.cancel_outlined, tone: StatusTone.warn),
  'no_show' => const StatusLabel(label: 'Tidak hadir', icon: Icons.person_off_outlined, tone: StatusTone.warn),
  _ => StatusLabel(label: status, icon: Icons.help_outline),
};

/// Satu janji pada layar klinik. Tidak pernah menampilkan keluhan: klinik memang tidak menerimanya dari database.
class AppointmentCard extends StatefulWidget {
  final ClinicAppointment appointment;
  final DateTime now;

  /// Tombol aksi (batal, tidak hadir, tagihan). Telepon/WhatsApp untuk janji batal selalu tampil.
  final bool actions;
  final bool showDoctor;
  final VoidCallback? onChanged;
  const AppointmentCard({
    super.key,
    required this.appointment,
    required this.now,
    this.actions = true,
    this.showDoctor = false,
    this.onChanged,
  });

  @override
  State<AppointmentCard> createState() => _AppointmentCardState();
}

class _AppointmentCardState extends State<AppointmentCard> {
  bool _working = false;

  ClinicAppointment get a => widget.appointment;

  Future<void> _run(Future<void> Function() action) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await action();
      widget.onChanged?.call();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(toAppException(e).message)));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _cancel() async {
    final repo = context.read<ClinicRepository>();
    final done = await showReasonDialog(
      context,
      title: 'Batalkan janji ${a.patientName}?',
      hint: 'Pasien akan diberi tahu alasannya.',
      confirmLabel: 'Batalkan janji',
      onSubmit: (reason) => repo.clinicCancel(a.id, reason),
    );
    if (done == true) widget.onChanged?.call();
  }

  Future<void> _noShow() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Tandai ${a.patientName} tidak hadir?'),
        content: const Text('Janji ditandai tidak hadir dan slotnya tidak dipakai lagi.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Batal')),
          TextButton(
            key: const Key('confirm_no_show'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Tandai tidak hadir'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(() => context.read<ClinicRepository>().markNoShow(a.id));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final noShowOk = a.status == 'confirmed' && !a.isWalkIn;
    final canNoShowNow = noShowOk && canMarkNoShow(a.startsAt, widget.now);
    return Card(
      key: Key('appt_${a.id}'),
      margin: const EdgeInsets.only(bottom: Gap.md),
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [
                if (a.queueNo != null) 'Antrean ${a.queueNo}',
                a.isWalkIn ? 'Datang langsung' : formatWibTime(a.startsAt),
              ].join(' · '),
              style: t.textTheme.labelLarge,
            ),
            Text(a.patientName, style: t.textTheme.titleMedium),
            if (widget.showDoctor) Text(a.doctorName, style: t.textTheme.bodyMedium),
            const SizedBox(height: Gap.sm),
            Align(alignment: Alignment.centerLeft, child: appointmentStatusLabel(a.status)),
            if (a.status == 'cancelled' && a.cancelReason != null)
              Padding(padding: const EdgeInsets.only(top: Gap.sm), child: Text('Alasan: ${a.cancelReason}')),
            if (a.status == 'cancelled' && a.patientPhone != null)
              Padding(
                padding: const EdgeInsets.only(top: Gap.sm),
                child: KeyedSubtree(
                  key: Key('contact_${a.id}'),
                  child: LinkActions(phone: a.patientPhone, whatsApp: true),
                ),
              ),
            if (widget.actions && (a.cancellable || noShowOk || a.billable)) ...[
              const SizedBox(height: Gap.sm),
              Wrap(
                spacing: Gap.sm,
                runSpacing: Gap.xs,
                children: [
                  if (a.cancellable)
                    TextButton(
                      key: Key('cancel_${a.id}'),
                      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                      onPressed: _working ? null : _cancel,
                      child: const Text('Batalkan'),
                    ),
                  if (noShowOk)
                    TextButton(
                      key: Key('noshow_${a.id}'),
                      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                      onPressed: _working || !canNoShowNow ? null : _noShow,
                      child: const Text('Tidak hadir'),
                    ),
                  if (a.billable)
                    TextButton(
                      key: Key('invoice_${a.id}'),
                      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                      onPressed: () => context.push('/mitra/tagihan/baru?janji=${a.id}'),
                      child: const Text('Buat tagihan'),
                    ),
                ],
              ),
              if (noShowOk && !canNoShowNow)
                Text('Tidak hadir bisa ditandai 30 menit setelah jam janji.', style: t.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

/// Dialog alasan (minimal 5 karakter) dengan tombol yang terkunci selama diproses. Galat dari server tampil di dalam
/// dialog supaya isian tidak hilang. Mengembalikan true bila berhasil.
Future<bool?> showReasonDialog(
  BuildContext context, {
  required String title,
  required String hint,
  required String confirmLabel,
  required Future<void> Function(String reason) onSubmit,
}) => showDialog<bool>(
  context: context,
  builder: (context) => _ReasonDialog(title: title, hint: hint, confirmLabel: confirmLabel, onSubmit: onSubmit),
);

class _ReasonDialog extends StatefulWidget {
  final String title;
  final String hint;
  final String confirmLabel;
  final Future<void> Function(String reason) onSubmit;
  const _ReasonDialog({required this.title, required this.hint, required this.confirmLabel, required this.onSubmit});

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = tidy(_text.text);
    if (reason.length < 5) {
      setState(() => _error = 'Alasan minimal 5 karakter.');
      return;
    }
    if (reason.length > 300) {
      setState(() => _error = 'Alasan maksimal 300 karakter.');
      return;
    }
    setState(() => _error = null);
    try {
      await widget.onSubmit(reason);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = toAppException(e).message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.hint),
          const SizedBox(height: Gap.md),
          TextField(
            key: const Key('reason'),
            controller: _text,
            maxLines: 3,
            maxLength: 300,
            decoration: const InputDecoration(labelText: 'Alasan (minimal 5 karakter)'),
          ),
          if (_error != null)
            Text(_error!, key: const Key('reason_error'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ),
    ),
    actions: [
      TextButton(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text('Kembali'),
      ),
      SizedBox(
        width: 180,
        child: PrimaryButton(key: const Key('reason_confirm'), label: widget.confirmLabel, onPressed: _submit),
      ),
    ],
  );
}
