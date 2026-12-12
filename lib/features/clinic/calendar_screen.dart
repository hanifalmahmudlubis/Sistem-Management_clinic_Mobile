import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/wib.dart';
import '../../models/clinic_ops.dart';
import 'ops_widgets.dart';
import 'partner_widgets.dart';

/// Tab Kalender: janji per hari (WIB), hanya untuk dilihat.
class CalendarScreen extends StatefulWidget {
  final DateTime Function()? clock;
  const CalendarScreen({super.key, this.clock});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late DateTime _day = wibDay((widget.clock ?? DateTime.now)());

  void _shift(int days) => setState(() => _day = _day.add(Duration(days: days)));

  Future<void> _pick() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2024),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _day = DateTime.utc(picked.year, picked.month, picked.day));
  }

  @override
  Widget build(BuildContext context) {
    final now = (widget.clock ?? DateTime.now)();
    return Scaffold(
      appBar: AppBar(title: const Text('Kalender')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.sm, Gap.sm, Gap.sm, 0),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('prev_day'),
                    tooltip: 'Hari sebelumnya',
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    onPressed: () => _shift(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: TextButton(
                      key: const Key('pick_day'),
                      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                      onPressed: _pick,
                      child: Text(formatDay(_day), textAlign: TextAlign.center),
                    ),
                  ),
                  IconButton(
                    key: const Key('next_day'),
                    tooltip: 'Hari berikutnya',
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    onPressed: () => _shift(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ClinicData<List<ClinicAppointment>>(
                reloadKey: _day,
                load: (repo, clinic) => repo.appointmentsOn(clinic.id, _day),
                isEmpty: (l) => l.isEmpty,
                emptyTitle: 'Tidak ada janji',
                emptyMessage: 'Belum ada janji pada tanggal ini.',
                builder: (context, list, clinic, reload) => PartnerList(
                  children: [
                    for (final a in list) AppointmentCard(appointment: a, now: now, actions: false, showDoctor: true),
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
