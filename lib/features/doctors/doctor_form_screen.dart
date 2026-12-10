import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/logic.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';

class DoctorFormScreen extends StatefulWidget {
  const DoctorFormScreen({super.key, this.doctor});
  final Doctor? doctor;

  @override
  State<DoctorFormScreen> createState() => _DoctorFormScreenState();
}

class _DoctorFormScreenState extends State<DoctorFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.doctor?.name);
  late final _spec = TextEditingController(text: widget.doctor?.specialization ?? 'Dokter Umum');
  late final _phone = TextEditingController(text: widget.doctor?.phone);
  late final _email = TextEditingController(text: widget.doctor?.email);
  late final _bio = TextEditingController(text: widget.doctor?.bio);
  late final _fee = TextEditingController(text: (widget.doctor?.fee ?? 0).toString());
  late bool _active = widget.doctor?.active ?? true;
  late final Map<String, DaySchedule> _schedule = {...?widget.doctor?.schedule};

  @override
  void dispose() {
    for (final c in [_name, _spec, _phone, _email, _bio, _fee]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<String?> _pickTime(String initial) async {
    final m = parseHm(initial) ?? 480;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
      builder: (ctx, child) => MediaQuery(data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    return t == null ? null : formatHm(t.hour * 60 + t.minute);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    for (final e in _schedule.entries) {
      if (parseHm(e.value.start)! >= parseHm(e.value.end)!) {
        return showSnack(context, 'Jam selesai ${weekdayNames[e.key]} harus setelah jam mulai', error: true);
      }
    }
    final repo = context.read<Session>().repo!;
    final nav = Navigator.of(context);
    final d = Doctor(
      id: widget.doctor?.id ?? '',
      name: _name.text.trim(),
      specialization: _spec.text.trim(),
      phone: _phone.text.trim(),
      email: _email.text.trim(),
      bio: _bio.text.trim(),
      fee: parseMoney(_fee.text),
      active: _active,
      schedule: _schedule,
    );
    if (await runAction(context, () => repo.saveDoctor(d), success: 'Dokter disimpan')) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.doctor != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Ubah Dokter' : 'Dokter Baru'),
        actions: [
          if (editing)
            IconButton(
              tooltip: 'Hapus dokter',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final repo = context.read<Session>().repo!;
                final nav = Navigator.of(context);
                if (!await confirm(
                  context,
                  title: 'Hapus dokter?',
                  message: 'Riwayat janji tetap tersimpan. Disarankan menonaktifkan saja.',
                  ok: 'Hapus',
                  danger: true,
                )) {
                  return;
                }
                if (context.mounted && await runAction(context, () => repo.deleteDoctor(widget.doctor!.id), success: 'Dokter dihapus')) {
                  nav.pop();
                }
              },
            ),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nama dokter (dengan gelar)'),
              validator: (v) => V.required(v, 'Nama'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _spec,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Spesialisasi / poli'),
              validator: (v) => V.required(v, 'Spesialisasi'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _fee,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Tarif konsultasi (Rp)', prefixText: 'Rp '),
              validator: V.money,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Telepon (opsional)'),
              validator: V.optionalPhone,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email (opsional)'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _bio,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Profil singkat (opsional)'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Aktif menerima pasien'),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
            const SectionTitle('Jadwal praktik mingguan', inset: false),
            for (final day in weekdayNames.entries)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Column(
                  children: [
                    SwitchListTile(
                      title: Text(day.value),
                      value: _schedule.containsKey(day.key),
                      onChanged: (on) =>
                          setState(() => on ? _schedule[day.key] = const DaySchedule('08:00', '12:00') : _schedule.remove(day.key)),
                    ),
                    if (_schedule[day.key] case final sch?)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.schedule),
                                label: Text('Mulai ${sch.start}'),
                                onPressed: () async {
                                  final v = await _pickTime(sch.start);
                                  if (v != null) setState(() => _schedule[day.key] = DaySchedule(v, sch.end));
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.schedule),
                                label: Text('Selesai ${sch.end}'),
                                onPressed: () async {
                                  final v = await _pickTime(sch.end);
                                  if (v != null) setState(() => _schedule[day.key] = DaySchedule(sch.start, v));
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            LoadingButton(label: 'Simpan', onPressed: _save),
          ],
        ),
      ),
    );
  }
}
