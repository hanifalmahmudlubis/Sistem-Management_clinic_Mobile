import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/patient_repository.dart';
import '../../models/appointment.dart';
import '../../state/reminder_sync.dart';
import '../auth/auth_widgets.dart';
import 'review_card.dart';
import 'visit_widgets.dart';

/// Rincian satu janji: kode booking, antrean langsung, ubah jadwal, dan batalkan.
class VisitScreen extends StatefulWidget {
  final String id;
  final DateTime Function()? clock;
  const VisitScreen({super.key, required this.id, this.clock});

  @override
  State<VisitScreen> createState() => _VisitScreenState();
}

class _VisitScreenState extends State<VisitScreen> {
  late Future<Appointment> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<PatientRepository>().appointment(widget.id);
  }

  void _reload() {
    final next = context.read<PatientRepository>().appointment(widget.id);
    setState(() {
      _future = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Detail janji')),
      body: SafeArea(
        child: FutureBuilder<Appointment>(
          future: _future,
          builder: (context, snap) => AsyncView<Appointment>(
            snapshot: snap,
            onRetry: _reload,
            builder: (context, a) => ContentWidth(
              child: _VisitBody(
                key: ValueKey('${a.id}-${a.status}-${a.startsAt}'),
                a: a,
                clock: widget.clock,
                onChanged: _reload,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VisitBody extends StatefulWidget {
  final Appointment a;
  final DateTime Function()? clock;
  final VoidCallback onChanged;
  const _VisitBody({
    super.key,
    required this.a,
    required this.clock,
    required this.onChanged,
  });

  @override
  State<_VisitBody> createState() => _VisitBodyState();
}

class _VisitBodyState extends State<_VisitBody> {
  String? _error;
  bool _cancelling = false;

  DateTime get _now => (widget.clock ?? DateTime.now)();

  Future<void> _reschedule() async {
    await context.push('/janji/${widget.a.id}/ubah');
    if (!mounted) return;
    unawaited(context.read<ReminderSync?>()?.refresh() ?? Future<void>.value());
    widget.onChanged();
  }

  Future<void> _cancel() async {
    if (_cancelling) return;
    _cancelling = true;
    try {
      await _confirmCancel();
    } finally {
      _cancelling = false;
    }
  }

  Future<void> _confirmCancel() async {
    final repo = context.read<PatientRepository>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Batalkan janji?'),
        content: const Text('Jam ini akan dilepas untuk pasien lain.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Tidak'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ya, batalkan'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _error = null);
    try {
      await repo.cancel(widget.a.id);
      if (!mounted) return;
      unawaited(
        context.read<ReminderSync?>()?.refresh() ?? Future<void>.value(),
      );
      widget.onChanged();
    } catch (e) {
      if (mounted) setState(() => _error = toAppException(e).message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.a;
    final t = Theme.of(context);
    final canChange = a.isChangeable;
    final beforeCutoff = a.beforeCutoff(_now);
    String? why;
    if (canChange && !beforeCutoff) {
      why =
          'Kurang dari 2 jam sebelum jam janji, jadi janji tidak bisa diubah atau dibatalkan lagi. Hubungi klinik bila perlu.';
    }
    final rescheduleBlocked = canChange && beforeCutoff && !a.reschedulesLeft;
    return ListView(
      padding: const EdgeInsets.all(Gap.edge),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: AppointmentStatus(a.status),
        ),
        const SizedBox(height: Gap.md),
        if (a.bookingCode != null && a.isOpen) ...[
          appointmentTicket(a),
          const SizedBox(height: Gap.md),
          const InfoPanel(
            'Tunjukkan kode ini ke petugas klinik saat tiba.',
            icon: Icons.qr_code_2,
          ),
        ] else
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.clinicName, style: t.textTheme.titleLarge),
                const SizedBox(height: Gap.sm),
                IconText(Icons.person_outline, a.doctorName),
                const SizedBox(height: Gap.xs),
                Row(
                  children: [
                    const Icon(Icons.event_outlined, size: 16),
                    const SizedBox(width: Gap.xs),
                    Expanded(
                      child: Text(
                        appointmentWhen(a),
                        key: const Key('visit-time'),
                        style: t.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
                if (a.status == 'cancelled' && a.cancelReason != null) ...[
                  const SizedBox(height: Gap.sm),
                  Text(a.cancelReason!),
                ],
              ],
            ),
          ),
        if (a.status == 'completed') ...[
          const SizedBox(height: Gap.xl),
          VisitReviewCard(appointment: a, clock: widget.clock),
        ],
        if (a.isToday(_now)) ...[
          const SizedBox(height: Gap.xl),
          if (a.isOpen)
            QueueCard(appointment: a, onStatusChanged: widget.onChanged)
          else
            _EndedCard(status: a.status),
        ],
        if (canChange) ...[
          const SizedBox(height: Gap.xl),
          if (why != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.md),
              child: Text(why, key: const Key('cutoff-note')),
            ),
          if (rescheduleBlocked)
            const Padding(
              padding: EdgeInsets.only(bottom: Gap.md),
              child: Text(
                'Jadwal janji ini sudah diubah 2 kali, jadi tidak bisa diubah lagi.',
                key: Key('limit-note'),
              ),
            ),
          OutlinedButton.icon(
            key: const Key('reschedule'),
            onPressed: beforeCutoff && a.reschedulesLeft ? _reschedule : null,
            icon: const Icon(Icons.edit_calendar_outlined),
            label: const Text('Ubah jadwal'),
          ),
          const SizedBox(height: Gap.sm),
          OutlinedButton.icon(
            key: const Key('cancel'),
            onPressed: beforeCutoff ? _cancel : null,
            icon: const Icon(Icons.cancel_outlined),
            label: const Text('Batalkan janji'),
          ),
          const SizedBox(height: Gap.sm),
          Text(
            'Perubahan jadwal: ${a.rescheduleCount} dari $maxReschedules kali dipakai.',
            style: t.textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: Gap.md),
        ErrorText(_error),
      ],
    );
  }
}

/// Kunjungan hari ini yang sudah berakhir: pesan netral, tanpa antrean.
class _EndedCard extends StatelessWidget {
  final String status;
  const _EndedCard({required this.status});

  @override
  Widget build(BuildContext context) =>
      AppCard(child: Text(endedMessage(status), key: const Key('queue-ended')));
}

String endedMessage(String status) => switch (status) {
  'completed' => 'Kunjungan selesai.',
  'cancelled' => 'Janji dibatalkan.',
  _ => 'Ditandai tidak hadir.',
};

/// Nomor antrean saya, nomor yang sedang dilayani, dan sisa orang di depan; diperbarui realtime.
/// [onStatusChanged] dipanggil (sekali per status) bila janji berubah status di server, agar layar memuat ulang janjinya.
class QueueCard extends StatefulWidget {
  final Appointment appointment;
  final VoidCallback? onStatusChanged;
  const QueueCard({super.key, required this.appointment, this.onStatusChanged});

  @override
  State<QueueCard> createState() => _QueueCardState();
}

class _QueueCardState extends State<QueueCard> {
  late final Stream<QueueView> _stream;
  String? _notified;

  @override
  void initState() {
    super.initState();
    _stream = context.read<PatientRepository>().watchQueue(widget.appointment);
  }

  void _maybeNotify(QueueView q) {
    if (!q.loaded ||
        q.status == widget.appointment.status ||
        _notified == q.status) {
      return;
    }
    _notified = q.status;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onStatusChanged?.call();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return AppCard(
      child: StreamBuilder<QueueView>(
        stream: _stream,
        builder: (context, snap) {
          final children = <Widget>[
            Text('Antrean hari ini', style: t.textTheme.titleMedium),
          ];
          final q = snap.data;
          if (q == null) {
            children.add(
              const Padding(
                padding: EdgeInsets.only(top: Gap.sm),
                child: Text('Memuat antrean...', key: Key('queue-loading')),
              ),
            );
          } else {
            _maybeNotify(q);
            if (q.reconnecting) {
              children.add(
                const Padding(
                  padding: EdgeInsets.only(top: Gap.sm),
                  child: StatusLabel(
                    label: 'Menyambung kembali',
                    icon: Icons.sync_problem_outlined,
                    tone: StatusTone.warn,
                  ),
                ),
              );
            }
            if (q.loaded) {
              children.add(const SizedBox(height: Gap.sm));
              children.addAll(_details(t, q));
            }
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          );
        },
      ),
    );
  }

  List<Widget> _details(ThemeData t, QueueView q) {
    if (q.ended) {
      return [Text(endedMessage(q.status), key: const Key('queue-ended'))];
    }
    if (!q.inQueue || q.myNo == null) {
      // Belum check-in: nomor Anda muncul setelah check-in; nomor yang dilayani ditampilkan hanya bila sudah ada.
      return [
        const Text(
          'Nomor antrean Anda muncul setelah check-in di klinik.',
          key: Key('queue-wait-checkin'),
        ),
        if (q.currentNo != null)
          Text(
            'Sedang dilayani: ${q.currentNo}',
            key: const Key('queue-current'),
          ),
      ];
    }
    return [
      Text(
        'Nomor Anda: ${q.myNo}',
        key: const Key('queue-mine'),
        style: t.textTheme.headlineSmall,
      ),
      Text(
        q.currentNo == null
            ? 'Belum ada yang dipanggil.'
            : 'Sedang dilayani: ${q.currentNo}',
        key: const Key('queue-current'),
      ),
      Text(
        q.status == 'in_progress'
            ? 'Giliran Anda sekarang.'
            : q.ahead == 0
            ? 'Anda yang berikutnya.'
            : '${q.ahead} orang lagi sebelum Anda',
        key: const Key('queue-ahead'),
        style: t.textTheme.titleMedium,
      ),
    ];
  }
}
