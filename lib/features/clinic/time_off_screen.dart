import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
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

/// Daftar cuti dokter yang akan datang dan tombol untuk menambah.
class TimeOffScreen extends StatefulWidget {
  final DateTime Function()? clock;
  const TimeOffScreen({super.key, this.clock});

  @override
  State<TimeOffScreen> createState() => _TimeOffScreenState();
}

class _TimeOffScreenState extends State<TimeOffScreen> {
  int _version = 0; // naik setelah kembali dari formulir agar daftar dimuat ulang

  @override
  Widget build(BuildContext context) {
    final today = wibDay((widget.clock ?? DateTime.now)());
    return PartnerScaffold(
      title: 'Cuti dokter',
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add_time_off'),
        onPressed: () async {
          await context.push('/mitra/cuti/baru');
          if (mounted) setState(() => _version++);
        },
        icon: const Icon(Icons.event_busy_outlined),
        label: const Text('Tambah cuti'),
      ),
      body: ClinicData<List<TimeOffEntry>>(
        reloadKey: _version,
        load: (repo, clinic) => repo.timeOffList(clinic.id, today: today),
        isEmpty: (l) => l.isEmpty,
        emptyTitle: 'Belum ada cuti',
        emptyMessage: 'Cuti dokter yang akan datang tampil di sini. Pasien tidak bisa memesan pada tanggal cuti.',
        builder: (context, list, clinic, reload) => PartnerList(
          children: [
            for (final t in list)
              Card(
                margin: const EdgeInsets.only(bottom: Gap.md),
                child: Padding(
                  padding: const EdgeInsets.all(Gap.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.doctorName, style: Theme.of(context).textTheme.titleMedium),
                      Text(t.from == t.to ? formatDay(t.from) : '${formatDay(t.from)} sampai ${formatDay(t.to)}'),
                      if (t.note != null) Text(t.note!),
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

enum _Review { none, ready }

/// Tambah cuti. Janji yang bentrok ditampilkan lebih dulu; membatalkannya butuh konfirmasi terpisah.
class TimeOffFormScreen extends StatefulWidget {
  final DateTime Function()? clock;
  const TimeOffFormScreen({super.key, this.clock});

  @override
  State<TimeOffFormScreen> createState() => _TimeOffFormScreenState();
}

class _TimeOffFormScreenState extends State<TimeOffFormScreen> with SubmitMixin {
  final _form = GlobalKey<FormState>();
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _note = TextEditingController();
  String? _doctorId;
  _Review _review = _Review.none;
  List<ClinicAppointment> _conflicts = const [];
  DateTime? _checkedFrom, _checkedTo;
  String? _checkedDoctor;

  @override
  void initState() {
    super.initState();
    for (final c in [_from, _to]) {
      c.addListener(_invalidate);
    }
  }

  @override
  void dispose() {
    for (final c in [_from, _to, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Mengubah doktor atau tanggal sesudah pemeriksaan membatalkan hasil pemeriksaan itu.
  void _invalidate() {
    if (_review == _Review.ready && (fieldToDb(_from.text) != (_checkedFrom == null ? null : dbDate(_checkedFrom!)) ||
        fieldToDb(_to.text) != (_checkedTo == null ? null : dbDate(_checkedTo!)))) {
      setState(() => _review = _Review.none);
    }
  }

  DateTime get _today => wibDay((widget.clock ?? DateTime.now)());

  String? _dateProblem() {
    final from = parseDate(_from.text), to = parseDate(_to.text);
    if (from == null || to == null) return null;
    if (from.isBefore(_today)) return 'Cuti tidak bisa dimulai sebelum hari ini.';
    if (to.isBefore(from)) return 'Tanggal selesai tidak boleh sebelum tanggal mulai.';
    if (to.isAfter(_today.add(const Duration(days: 366)))) return 'Cuti paling jauh 1 tahun ke depan.';
    return null;
  }

  Future<void> _check() async {
    if (!_form.currentState!.validate()) return;
    final problem = _dateProblem();
    if (problem != null) {
      setState(() => error = problem);
      return;
    }
    final repo = context.read<ClinicRepository>();
    final from = parseDate(_from.text)!, to = parseDate(_to.text)!;
    await submit(() async {
      final list = await repo.timeOffConflicts(_doctorId!, from, to);
      if (!mounted) return;
      setState(() {
        _conflicts = list;
        _review = _Review.ready;
        _checkedFrom = from;
        _checkedTo = to;
        _checkedDoctor = _doctorId;
      });
    });
  }

  Future<void> _save() async {
    final repo = context.read<ClinicRepository>();
    final cancel = _conflicts.isNotEmpty;
    final id = _checkedDoctor!, from = _checkedFrom!, to = _checkedTo!;
    await submit(() async {
      try {
        await repo.addTimeOff(
          doctorId: id,
          from: from,
          to: to,
          note: tidy(_note.text).isEmpty ? null : tidy(_note.text),
          cancelConflicts: cancel,
        );
      } on Object catch (e) {
        // Ada janji baru sejak diperiksa: tampilkan daftar terbaru, jangan membatalkan tanpa konfirmasi.
        if (toAppException(e).code == 'has_conflicts') {
          final fresh = await repo.timeOffConflicts(id, from, to);
          if (mounted) setState(() => _conflicts = fresh);
        }
        rethrow;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(cancel ? 'Cuti disimpan dan ${_conflicts.length} janji dibatalkan.' : 'Cuti disimpan.')),
      );
      context.pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return PartnerScaffold(
      title: 'Tambah cuti',
      body: ClinicData<List<StaffDoctor>>(
        load: (repo, clinic) async => [
          for (final d in await repo.doctors(clinic.id))
            if (d.status == DoctorStatus.approved || d.status == DoctorStatus.pending) d,
        ],
        isEmpty: (l) => l.isEmpty,
        emptyTitle: 'Belum ada dokter',
        emptyMessage: 'Tambahkan dokter lebih dulu.',
        builder: (context, doctors, clinic, reload) => PartnerList(
          children: [
            Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    key: const Key('doctor'),
                    initialValue: doctors.any((d) => d.id == _doctorId) ? _doctorId : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Dokter'),
                    items: [for (final d in doctors) DropdownMenuItem(value: d.id, child: Text(d.name, overflow: TextOverflow.ellipsis))],
                    onChanged: (v) => setState(() {
                      _doctorId = v;
                      if (v != _checkedDoctor) _review = _Review.none;
                    }),
                    validator: (v) => v == null ? 'Pilih dokter' : null,
                  ),
                  gapField,
                  DateField(fieldKey: 'from', controller: _from, label: 'Mulai cuti'),
                  gapField,
                  DateField(fieldKey: 'to', controller: _to, label: 'Selesai cuti'),
                  gapField,
                  TextFormField(
                    key: const Key('note'),
                    controller: _note,
                    maxLength: 200,
                    decoration: const InputDecoration(labelText: 'Catatan (opsional)'),
                  ),
                  const SizedBox(height: Gap.sm),
                  ErrorText(error),
                  if (_review == _Review.none)
                    PrimaryButton(key: const Key('check'), label: 'Periksa janji yang bentrok', busy: busy, onPressed: _check),
                ],
              ),
            ),
            if (_review == _Review.ready) ...[
              const SizedBox(height: Gap.md),
              if (_conflicts.isEmpty) ...[
                const Text('Tidak ada janji yang bentrok pada tanggal ini.', key: Key('no_conflicts')),
                const SizedBox(height: Gap.lg),
                PrimaryButton(key: const Key('save'), label: 'Simpan cuti', busy: busy, onPressed: _save),
              ] else ...[
                Text(
                  '${_conflicts.length} janji bentrok dengan cuti ini',
                  key: const Key('conflicts_title'),
                  style: t.textTheme.titleMedium,
                ),
                const SizedBox(height: Gap.xs),
                const Text(
                  'Jika Anda melanjutkan, janji ini dibatalkan dengan alasan "Dokter cuti" dan pasien yang punya akun diberi tahu. '
                  'Hubungi pasien tanpa akun sendiri.',
                ),
                const SizedBox(height: Gap.md),
                for (final a in _conflicts)
                  Card(
                    key: Key('conflict_${a.id}'),
                    margin: const EdgeInsets.only(bottom: Gap.sm),
                    child: Padding(
                      padding: const EdgeInsets.all(Gap.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${formatWibDateLong(a.startsAt)} · ${formatWibTime(a.startsAt)} WIB', style: t.textTheme.labelLarge),
                          Text(a.patientName, style: t.textTheme.titleSmall),
                          if (a.patientPhone != null) Text(a.patientPhone!),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: Gap.md),
                PrimaryButton(
                  key: const Key('save_cancel'),
                  label: 'Simpan cuti dan batalkan ${_conflicts.length} janji',
                  busy: busy,
                  onPressed: _save,
                ),
                const SizedBox(height: Gap.sm),
                OutlinedButton(
                  key: const Key('back_to_edit'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: busy ? null : () => setState(() => _review = _Review.none),
                  child: const Text('Ubah tanggal'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
