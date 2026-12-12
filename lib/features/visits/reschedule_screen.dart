import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/patient_repository.dart';
import '../../models/appointment.dart';
import '../auth/auth_widgets.dart';
import '../booking/slot_picker.dart';
import 'visit_widgets.dart';

/// Ubah jadwal ke jam lain pada dokter yang sama (maksimal 2 kali, paling lambat 2 jam sebelum mulai).
class RescheduleScreen extends StatefulWidget {
  final String id;
  final DateTime Function()? clock;
  const RescheduleScreen({super.key, required this.id, this.clock});

  @override
  State<RescheduleScreen> createState() => _RescheduleScreenState();
}

class _RescheduleScreenState extends State<RescheduleScreen> {
  late Future<Appointment> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<PatientRepository>().appointment(widget.id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ubah jadwal')),
      body: SafeArea(
        child: FutureBuilder<Appointment>(
          future: _future,
          builder: (context, snap) => AsyncView<Appointment>(
            snapshot: snap,
            onRetry: () => setState(() {
              _future = context.read<PatientRepository>().appointment(widget.id);
            }),
            builder: (context, a) => ContentWidth(child: _Form(a: a, clock: widget.clock)),
          ),
        ),
      ),
    );
  }
}

class _Form extends StatefulWidget {
  final Appointment a;
  final DateTime Function()? clock;
  const _Form({required this.a, this.clock});

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> with SlotLoading<_Form> {
  late DateTime _day;
  DateTime? _selected;
  String? _error;

  DateTime get _today => wibDay((widget.clock ?? DateTime.now)());

  @override
  void initState() {
    super.initState();
    final d = wibDay(widget.a.startsAt);
    _day = d.isBefore(_today) ? _today : d;
    loadSlots(widget.a.doctorId, _day);
  }

  Future<void> _save() async {
    final repo = context.read<PatientRepository>();
    setState(() => _error = null);
    try {
      await repo.reschedule(widget.a.id, _selected!);
      if (mounted) context.pop();
    } catch (e) {
      if (!mounted) return;
      final err = toAppException(e);
      setState(() {
        _error = err.message;
        if (err.code == 'slot_taken') _selected = null;
      });
      if (err.code == 'slot_taken') loadSlots(widget.a.doctorId, _day);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.a;
    return ListView(
      padding: const EdgeInsets.all(Gap.lg),
      children: [
        Text(a.doctorName, style: Theme.of(context).textTheme.titleMedium),
        Text('Jadwal sekarang: ${appointmentWhen(a)}'),
        const SizedBox(height: Gap.xl),
        SlotPicker(
          today: _today,
          day: _day,
          onDay: (d) {
            setState(() {
              _day = d;
              _selected = null;
              _error = null;
            });
            loadSlots(a.doctorId, d);
          },
          slots: slots,
          selected: _selected,
          onSlot: (s) => setState(() {
            _selected = s.startsAt;
            _error = null;
          }),
          onRetry: () => loadSlots(a.doctorId, _day),
        ),
        const SizedBox(height: Gap.xl),
        ErrorText(_error),
        PrimaryButton(
          key: const Key('save-reschedule'),
          label: 'Simpan jadwal baru',
          onPressed: _selected == null ? null : _save,
        ),
      ],
    );
  }
}
