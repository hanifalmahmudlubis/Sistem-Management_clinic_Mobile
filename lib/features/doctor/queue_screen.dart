import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/doctor_repository.dart';
import '../../models/doctor_work.dart';
import '../clinic/partner_widgets.dart';
import 'doctor_widgets.dart';

class _QueueData {
  final DoctorProfile profile;
  final DoctorQueue queue;
  const _QueueData(this.profile, this.queue);
}

/// Tab Antrean: pasien hari ini, pasien yang sedang diperiksa, dan tombol panggil/lewati.
/// Menandai tidak hadir adalah tugas klinik (server hanya mengizinkan klinik), jadi tidak ada di sini.
class DoctorQueueScreen extends StatefulWidget {
  /// Hanya untuk tes; bawaannya waktu perangkat.
  final DateTime Function()? clock;
  const DoctorQueueScreen({super.key, this.clock});

  @override
  State<DoctorQueueScreen> createState() => _DoctorQueueScreenState();
}

class _DoctorQueueScreenState extends State<DoctorQueueScreen> {
  late Future<_QueueData> _future;
  String? _message;
  bool _messageIsError = false;

  DateTime get _now => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_QueueData> _load() async {
    final repo = context.read<DoctorRepository>();
    final profile = await repo.me();
    final queue = profile.isActive ? await repo.todayQueue(_now) : const DoctorQueue([]);
    return _QueueData(profile, queue);
  }

  void _reload() => setState(() {
    _future = _load();
  });

  void _say(String? text, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = text;
      _messageIsError = error;
    });
  }

  Future<void> _callNext() async {
    _say(null);
    try {
      final id = await context.read<DoctorRepository>().callNext();
      // NULL bukan galat: tidak ada yang menunggu (atau pasien terakhir sudah diambil proses lain).
      if (id == null) _say('Tidak ada pasien menunggu.');
    } catch (e) {
      _say(toAppException(e).message, error: true);
    }
    if (mounted) _reload();
  }

  Future<void> _skip(QueueEntry e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Lewati pasien ini?'),
        content: const Text('Pasien dipindah ke akhir antrean dan nomornya tetap sama.'),
        actions: [
          TextButton(
            key: const Key('skip_cancel'),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            key: const Key('skip_confirm'),
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Lewati'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    _say(null);
    try {
      await context.read<DoctorRepository>().skip(e.id);
    } catch (err) {
      _say(toAppException(err).message, error: true);
    }
    if (mounted) _reload();
  }

  Future<void> _open(String path) async {
    await context.push(path);
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Antrean')),
      body: SafeArea(
        child: FutureBuilder<_QueueData>(
          future: _future,
          builder: (context, snap) => AsyncView<_QueueData>(
            snapshot: snap,
            onRetry: _reload,
            builder: (context, d) => RefreshIndicator(
              onRefresh: () async => _reload(),
              child: PartnerList(children: _children(context, d)),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _children(BuildContext context, _QueueData d) {
    final t = Theme.of(context);
    final head = [Text(formatWibDateLong(_now), style: t.textTheme.titleMedium), const SizedBox(height: Gap.md)];
    if (!d.profile.isActive) return [...head, const InactiveDoctorView()];
    final q = d.queue;
    final current = q.current;
    final waiting = q.waiting;
    final notArrived = q.notArrived;
    final done = q.done;
    return [
      ...head,
      if (current != null) _currentCard(context, current),
      PrimaryButton(
        key: const Key('call_next'),
        label: 'Panggil berikutnya',
        icon: Icons.campaign_outlined,
        onPressed: current == null ? _callNext : null,
      ),
      if (current != null)
        Padding(
          padding: const EdgeInsets.only(top: Gap.xs),
          child: Text(
            'Selesaikan rekam medis pasien saat ini untuk memanggil berikutnya.',
            style: t.textTheme.bodySmall,
          ),
        ),
      if (_message != null)
        Padding(
          padding: const EdgeInsets.only(top: Gap.md),
          child: Text(
            _message!,
            key: const Key('queue_message'),
            style: _messageIsError ? TextStyle(color: t.colorScheme.error) : t.textTheme.bodyMedium,
          ),
        ),
      const SizedBox(height: Gap.md),
      OutlinedButton.icon(
        key: const Key('queue_reload'),
        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: _reload,
        icon: const Icon(Icons.refresh),
        label: const Text('Muat ulang'),
      ),
      _heading(context, 'Menunggu (${waiting.length})'),
      if (waiting.isEmpty) const Text('Tidak ada pasien yang menunggu.'),
      for (final e in waiting) _tile(context, e, key: 'waiting_${e.id}'),
      if (notArrived.isNotEmpty) ...[
        _heading(context, 'Belum check-in (${notArrived.length})'),
        const Text('Klinik yang mencatat check-in dan menandai pasien tidak hadir.'),
        for (final e in notArrived) _tile(context, e, key: 'later_${e.id}'),
      ],
      if (done.isNotEmpty) ...[
        _heading(context, 'Selesai (${done.length})'),
        for (final e in done) _tile(context, e, key: 'done_${e.id}'),
      ],
    ];
  }

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: Gap.xl, bottom: Gap.sm),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _tile(BuildContext context, QueueEntry e, {required String key}) => Card(
    key: Key(key),
    margin: const EdgeInsets.only(bottom: Gap.sm),
    child: ListTile(
      minVerticalPadding: Gap.md,
      leading: CircleAvatar(child: Text(e.queueNo == null ? '–' : '${e.queueNo}')),
      title: Text(e.patientName),
      subtitle: Text('Jam janji ${formatWibTime(e.startsAt)}${e.isWalkIn ? ' · datang langsung' : ''}'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _open('/dokter/pasien/${e.id}'),
    ),
  );

  Widget _currentCard(BuildContext context, QueueEntry e) {
    final t = Theme.of(context);
    return Card(
      key: const Key('current_card'),
      margin: const EdgeInsets.only(bottom: Gap.lg),
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const StatusLabel(label: 'Sedang diperiksa', icon: Icons.medical_services_outlined, tone: StatusTone.good),
            const SizedBox(height: Gap.sm),
            Text(e.patientName, style: t.textTheme.titleLarge),
            if (e.queueNo != null) Text('Nomor antrean ${e.queueNo}'),
            const SizedBox(height: Gap.md),
            FilledButton.icon(
              key: const Key('open_record_current'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: () => _open('/dokter/rekam/${e.id}'),
              icon: const Icon(Icons.edit_note),
              label: const Text('Isi rekam medis'),
            ),
            const SizedBox(height: Gap.sm),
            OutlinedButton.icon(
              key: const Key('open_patient_current'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: () => _open('/dokter/pasien/${e.id}'),
              icon: const Icon(Icons.person_search_outlined),
              label: const Text('Data pasien'),
            ),
            const SizedBox(height: Gap.sm),
            OutlinedButton.icon(
              key: const Key('skip_current'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: () => _skip(e),
              icon: const Icon(Icons.skip_next_outlined),
              label: const Text('Lewati'),
            ),
          ],
        ),
      ),
    );
  }
}
