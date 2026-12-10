import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/logic.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';
import '../patients/patient_picker.dart';

/// Booking: pilih (pasien) → dokter → tanggal → slot tersedia → keluhan.
class BookingScreen extends StatefulWidget {
  const BookingScreen({super.key, this.patient});
  final Patient? patient;

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  static const _daysAhead = 30;
  Patient? _patient;
  Doctor? _doctor;
  DateTime? _date;
  String? _time;
  final _complaint = TextEditingController();

  @override
  void initState() {
    super.initState();
    _patient = widget.patient;
  }

  @override
  void dispose() {
    _complaint.dispose();
    super.dispose();
  }

  Future<void> _submit(Session s) async {
    final user = s.user!;
    final isPatient = user.role == Roles.patient;
    final pid = isPatient ? user.uid : _patient?.id;
    final pname = isPatient ? user.name : _patient?.name;
    if (pid == null || pname == null) return showSnack(context, 'Pilih pasien terlebih dahulu', error: true);
    if (_doctor == null || _date == null || _time == null) return showSnack(context, 'Lengkapi dokter, tanggal, dan jam', error: true);
    final nav = Navigator.of(context);
    final ok = await runAction(
      context,
      () => s.repo!.book(
        patientId: pid,
        patientName: pname,
        doctor: _doctor!,
        date: dateKey(_date!),
        time: _time!,
        complaint: _complaint.text,
        createdBy: user.uid,
        // Booking oleh staf langsung terkonfirmasi; booking pasien menunggu konfirmasi klinik.
        status: isPatient ? ApptStatus.pending : ApptStatus.confirmed,
      ),
      success: isPatient ? 'Janji dibuat. Menunggu konfirmasi klinik.' : 'Janji temu dibuat.',
    );
    if (ok) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final repo = s.repo!;
    final t = Theme.of(context);
    final isPatient = s.user!.role == Roles.patient;
    final today = DateTime.now();
    final days = List.generate(_daysAhead, (i) => DateTime(today.year, today.month, today.day + i));

    return Scaffold(
      appBar: AppBar(title: const Text('Buat Janji Temu')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          if (!isPatient) ...[
            const SectionTitle('1. Pasien'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Card(
                child: ListTile(
                  leading: _patient == null ? const Icon(Icons.person_search) : InitialsAvatar(_patient!.name),
                  title: Text(_patient?.name ?? 'Pilih pasien'),
                  subtitle: Text(_patient == null ? 'Cari pasien atau tambah pasien baru' : '${_patient!.mrn} · ${_patient!.phone}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final p = await pickPatient(context);
                    if (p != null) setState(() => _patient = p);
                  },
                ),
              ),
            ),
          ],
          SectionTitle(isPatient ? '1. Pilih dokter' : '2. Dokter'),
          StreamView<List<Doctor>>(
            stream: () => repo.doctors(activeOnly: true),
            deps: [repo.clinicId],
            builder: (context, doctors) {
              if (doctors.isEmpty) {
                return const EmptyView(
                  icon: Icons.medical_services_outlined,
                  title: 'Belum ada dokter aktif',
                  message: 'Admin klinik perlu menambahkan dokter & jadwal.',
                );
              }
              return Column(
                children: [
                  for (final d in doctors)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Card(
                        color: _doctor?.id == d.id ? t.colorScheme.primaryContainer : null,
                        child: ListTile(
                          leading: InitialsAvatar(d.name),
                          title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text('${d.specialization}\n${d.scheduleSummary}'),
                          isThreeLine: true,
                          trailing: d.fee > 0 ? Text(rupiah(d.fee), style: t.textTheme.labelLarge) : null,
                          onTap: () => setState(() {
                            _doctor = d;
                            _time = null;
                            if (_date != null && d.scheduleOn(_date!) == null) _date = null;
                          }),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          if (_doctor != null) ...[
            SectionTitle(isPatient ? '2. Tanggal' : '3. Tanggal'),
            SizedBox(
              height: 84,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: days.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final d = days[i];
                  final open = _doctor!.scheduleOn(d) != null;
                  final selected = _date != null && dateKey(_date!) == dateKey(d);
                  return _DateChip(
                    date: d,
                    enabled: open,
                    selected: selected,
                    onTap: () => setState(() {
                      _date = d;
                      _time = null;
                    }),
                  );
                },
              ),
            ),
          ],
          if (_doctor != null && _date != null) ...[
            SectionTitle(isPatient ? '3. Jam' : '4. Jam'),
            StreamView<Set<String>>(
              stream: () => repo.takenSlots(_doctor!.id, dateKey(_date!)),
              deps: [_doctor!.id, dateKey(_date!)],
              builder: (context, taken) {
                final slots = availableSlots(
                  day: _doctor!.scheduleOn(_date!),
                  slotMinutes: s.clinic!.slotMinutes,
                  date: _date!,
                  taken: taken,
                  now: DateTime.now(),
                );
                if (slots.isEmpty) {
                  return const EmptyView(icon: Icons.hourglass_empty, title: 'Slot penuh', message: 'Pilih tanggal lain.');
                }
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final slot in slots)
                        ChoiceChip(label: Text(slot), selected: _time == slot, onSelected: (_) => setState(() => _time = slot)),
                    ],
                  ),
                );
              },
            ),
            SectionTitle(isPatient ? '4. Keluhan' : '5. Keluhan'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _complaint,
                maxLines: 3,
                maxLength: 300,
                decoration: const InputDecoration(hintText: 'Contoh: demam 3 hari, batuk', labelText: 'Keluhan (opsional)'),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LoadingButton(
              label: 'Konfirmasi janji',
              icon: Icons.event_available,
              onPressed: _time == null ? null : () => _submit(s),
            ),
          ),
        ],
      ),
    );
  }
}

class _DateChip extends StatelessWidget {
  const _DateChip({required this.date, required this.enabled, required this.selected, required this.onTap});
  final DateTime date;
  final bool enabled, selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final fg = selected ? c.onPrimary : (enabled ? c.onSurface : c.outline);
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      excludeSemantics: true,
      label: '${longDate(date)}${enabled ? '' : ', dokter tidak praktik'}',
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: enabled ? onTap : null,
        child: Container(
          width: 60,
          decoration: BoxDecoration(
            color: selected ? c.primary : c.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? c.primary : c.outlineVariant),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(DateFormat('EEE', 'id_ID').format(date), style: TextStyle(color: fg, fontSize: 12)),
              Text(
                '${date.day}',
                style: TextStyle(color: fg, fontSize: 20, fontWeight: FontWeight.w800),
              ),
              Text(DateFormat('MMM', 'id_ID').format(date), style: TextStyle(color: fg, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}
