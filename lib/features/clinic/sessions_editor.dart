import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart' show dayNames;
import '../../data/clinic_repository.dart';
import '../../models/clinic.dart' show TimeRange;
import '../../models/partner.dart';
import '../auth/auth_widgets.dart';
import 'partner_widgets.dart';

/// Memeriksa jadwal mingguan: jam sah, selesai setelah mulai, dan tidak tumpang tindih di hari yang sama.
/// Mengembalikan pesan galat atau null.
String? validateWeekly(WeeklyHours h) {
  for (final e in h.entries) {
    final ranges = [...e.value]..sort((a, b) => a.start.compareTo(b.start));
    for (var i = 0; i < ranges.length; i++) {
      if (ranges[i].start.compareTo(ranges[i].end) >= 0) {
        return '${dayNames[e.key - 1]}: jam selesai harus setelah jam mulai.';
      }
      if (i > 0 && ranges[i].start.compareTo(ranges[i - 1].end) < 0) {
        return '${dayNames[e.key - 1]}: rentang jam tumpang tindih.';
      }
    }
  }
  return null;
}

class _RangeRow {
  final TextEditingController start;
  final TextEditingController end;
  _RangeRow(String s, String e) : start = TextEditingController(text: s), end = TextEditingController(text: e);
  void dispose() {
    start.dispose();
    end.dispose();
  }
}

/// Penyunting jadwal mingguan (jam buka klinik atau sesi praktik dokter). Jam dalam WIB.
class WeeklyHoursEditor extends StatefulWidget {
  final WeeklyHours initial;
  final Future<void> Function(WeeklyHours) onSave;
  final String saveLabel;
  const WeeklyHoursEditor({super.key, required this.initial, required this.onSave, this.saveLabel = 'Simpan jadwal'});

  @override
  State<WeeklyHoursEditor> createState() => _WeeklyHoursEditorState();
}

class _WeeklyHoursEditorState extends State<WeeklyHoursEditor> with SubmitMixin {
  final _form = GlobalKey<FormState>();
  late final Map<int, List<_RangeRow>> _rows = {
    for (var d = 1; d <= 7; d++) d: [for (final r in widget.initial[d] ?? const <TimeRange>[]) _RangeRow(r.start, r.end)],
  };
  String? _saved;

  @override
  void dispose() {
    for (final list in _rows.values) {
      for (final r in list) {
        r.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saved = null);
    if (!_form.currentState!.validate()) return;
    final hours = <int, List<TimeRange>>{
      for (final e in _rows.entries)
        if (e.value.isNotEmpty)
          e.key: [for (final r in e.value) TimeRange(parseTime(r.start.text)!, parseTime(r.end.text)!)],
    };
    final problem = validateWeekly(hours);
    if (problem != null) {
      setState(() => error = problem);
      return;
    }
    await submit(() async {
      await widget.onSave(hours);
      if (mounted) setState(() => _saved = 'Jadwal tersimpan.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var d = 1; d <= 7; d++) ...[
            Row(
              children: [
                Expanded(child: Text(dayNames[d - 1], style: t.textTheme.titleSmall)),
                TextButton.icon(
                  key: Key('add_$d'),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => setState(() => _rows[d]!.add(_RangeRow('08:00', '12:00'))),
                  icon: const Icon(Icons.add),
                  label: const Text('Tambah jam'),
                ),
              ],
            ),
            if (_rows[d]!.isEmpty) Text('Tutup / tidak praktik', style: t.textTheme.bodySmall),
            for (final r in _rows[d]!)
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: r.start,
                        keyboardType: TextInputType.datetime,
                        decoration: const InputDecoration(labelText: 'Mulai', hintText: '08:00'),
                        validator: V.time,
                      ),
                    ),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: TextFormField(
                        controller: r.end,
                        keyboardType: TextInputType.datetime,
                        decoration: const InputDecoration(labelText: 'Selesai', hintText: '12:00'),
                        validator: V.time,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Hapus rentang',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => setState(() {
                        _rows[d]!.remove(r);
                        r.dispose();
                      }),
                    ),
                  ],
                ),
              ),
            const Divider(),
          ],
          const SizedBox(height: Gap.md),
          ErrorText(error),
          if (_saved != null) Padding(padding: const EdgeInsets.only(bottom: Gap.sm), child: Text(_saved!)),
          PrimaryButton(key: const Key('save_hours'), label: widget.saveLabel, busy: busy, onPressed: _save),
        ],
      ),
    );
  }
}

/// Jadwal praktik mingguan satu dokter (klinik approved).
class DoctorSessionsScreen extends StatefulWidget {
  final String doctorId;
  const DoctorSessionsScreen({super.key, required this.doctorId});

  @override
  State<DoctorSessionsScreen> createState() => _DoctorSessionsScreenState();
}

class _DoctorSessionsScreenState extends State<DoctorSessionsScreen> {
  late Future<WeeklyHours> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<ClinicRepository>().doctorSessions(widget.doctorId);
  }

  void _reload() {
    final next = context.read<ClinicRepository>().doctorSessions(widget.doctorId);
    setState(() {
      _future = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.read<ClinicRepository>();
    return PartnerScaffold(
      title: 'Jadwal praktik',
      body: FutureBuilder<WeeklyHours>(
        future: _future,
        builder: (context, snap) => AsyncView<WeeklyHours>(
          snapshot: snap,
          onRetry: _reload,
          builder: (context, hours) => PartnerList(
            children: [
              const Text('Jam dalam WIB. Perubahan jadwal tidak membatalkan janji yang sudah dibuat.'),
              const SizedBox(height: Gap.lg),
              WeeklyHoursEditor(
                initial: hours,
                onSave: (h) => repo.saveDoctorSessions(widget.doctorId, h),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
