import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/logic.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';
import 'appointment_tile.dart';
import 'booking_screen.dart';

/// Staf: janji per tanggal + filter status. Pasien ([mine]): semua janji miliknya.
class AppointmentsScreen extends StatefulWidget {
  const AppointmentsScreen({super.key, this.mine = false});
  final bool mine;

  @override
  State<AppointmentsScreen> createState() => _AppointmentsScreenState();
}

class _AppointmentsScreenState extends State<AppointmentsScreen> {
  DateTime _date = DateTime.now();
  String? _status; // null = semua

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (d != null) setState(() => _date = d);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final repo = s.repo!;
    final fab = FloatingActionButton.extended(
      heroTag: null, // banyak FAB hidup bersamaan di IndexedStack
      onPressed: () => push(context, const BookingScreen()),
      icon: const Icon(Icons.add),
      label: const Text('Buat janji'),
    );

    if (widget.mine) {
      return Scaffold(
        appBar: AppBar(title: const Text('Janji Saya')),
        floatingActionButton: fab,
        body: StreamView<List<Appointment>>(
          stream: () => repo.appointmentsOfPatient(s.user!.uid),
          deps: [repo.clinicId, s.user!.uid],
          builder: (context, list) {
            if (list.isEmpty) {
              return const EmptyView(
                icon: Icons.event_note_outlined,
                title: 'Belum ada janji temu',
                message: 'Tekan "Buat janji" untuk memesan jadwal dokter.',
              );
            }
            final today = dateKey(DateTime.now());
            final upcoming =
                list
                    .where((a) => a.date.compareTo(today) >= 0 && ApptStatus.holdsSlot(a.status) && a.status != ApptStatus.completed)
                    .toList()
                  ..sort((a, b) => a.start.compareTo(b.start));
            final past = list.where((a) => !upcoming.contains(a)).toList();
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
              children: [
                if (upcoming.isNotEmpty) const SectionTitle('Akan datang', inset: false),
                for (final a in upcoming)
                  Padding(padding: const EdgeInsets.only(bottom: 10), child: AppointmentTile(a, showDate: true, showPatient: false)),
                if (past.isNotEmpty) const SectionTitle('Riwayat', inset: false),
                for (final a in past)
                  Padding(padding: const EdgeInsets.only(bottom: 10), child: AppointmentTile(a, showDate: true, showPatient: false)),
              ],
            );
          },
        ),
      );
    }

    final key = dateKey(_date);
    return Scaffold(
      appBar: AppBar(title: const Text('Janji Temu')),
      floatingActionButton: fab,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Hari sebelumnya',
                  onPressed: () => setState(() => _date = _date.subtract(const Duration(days: 1))),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: TextButton.icon(onPressed: _pickDate, icon: const Icon(Icons.calendar_month), label: Text(longDate(_date))),
                ),
                IconButton(
                  tooltip: 'Hari berikutnya',
                  onPressed: () => setState(() => _date = _date.add(const Duration(days: 1))),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final st in [null, ...ApptStatus.all])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(st == null ? 'Semua' : ApptStatus.labels[st]!),
                      selected: _status == st,
                      onSelected: (_) => setState(() => _status = st),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: StreamView<List<Appointment>>(
              stream: () => repo.appointmentsOn(key),
              deps: [repo.clinicId, key],
              builder: (context, list) {
                final shown = _status == null ? list : list.where((a) => a.status == _status).toList();
                if (shown.isEmpty) {
                  return const EmptyView(
                    icon: Icons.event_busy_outlined,
                    title: 'Tidak ada janji',
                    message: 'Tidak ada janji temu untuk filter ini.',
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: shown.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => AppointmentTile(shown[i], showDoctor: true),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
