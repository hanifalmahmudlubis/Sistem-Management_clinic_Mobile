import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';

/// Form rekam medis SOAP. Menyimpan = janji temu selesai.
class RecordFormScreen extends StatefulWidget {
  const RecordFormScreen({super.key, required this.appointment});
  final Appointment appointment;

  @override
  State<RecordFormScreen> createState() => _RecordFormScreenState();
}

class _RecordFormScreenState extends State<RecordFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _s = TextEditingController(text: widget.appointment.complaint);
  final _o = TextEditingController();
  final _a = TextEditingController();
  final _p = TextEditingController();
  final _rx = TextEditingController();
  final _notes = TextEditingController();

  @override
  void dispose() {
    for (final c in [_s, _o, _a, _p, _rx, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final a = widget.appointment;
    final repo = context.read<Session>().repo!;
    final nav = Navigator.of(context);
    final record = MedicalRecord(
      id: '',
      appointmentId: a.id,
      patientId: a.patientId,
      patientName: a.patientName,
      doctorId: a.doctorId,
      doctorName: a.doctorName,
      subjective: _s.text.trim(),
      objective: _o.text.trim(),
      assessment: _a.text.trim(),
      plan: _p.text.trim(),
      notes: _notes.text.trim(),
      prescriptions: _rx.text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList(),
      date: DateTime.now(),
    );
    final ok = await runAction(context, () => repo.saveRecordAndComplete(record, a), success: 'Rekam medis disimpan, janji selesai');
    if (ok) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    Widget field(TextEditingController c, String label, String hint, {int lines = 3, String? Function(String?)? validator}) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: c,
        minLines: 1,
        maxLines: lines,
        validator: validator,
        decoration: InputDecoration(labelText: label, hintText: hint, alignLabelWithHint: true),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text('Rekam Medis · ${widget.appointment.patientName}')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            field(_s, 'S — Keluhan pasien', 'Keluhan utama, riwayat penyakit'),
            field(_o, 'O — Hasil pemeriksaan', 'TD 120/80, Nadi 80, Suhu 37.5°C, ...'),
            field(_a, 'A — Diagnosis *', 'Contoh: ISPA (J06.9)', lines: 2, validator: (v) => V.required(v, 'Diagnosis')),
            field(_p, 'P — Rencana / tindakan', 'Edukasi, kontrol 3 hari lagi, ...'),
            field(_rx, 'Resep (satu obat per baris)', 'Paracetamol 500mg 3x1\nAmoxicillin 500mg 3x1', lines: 6),
            field(_notes, 'Catatan tambahan', ''),
            const SizedBox(height: 8),
            LoadingButton(label: 'Simpan & selesaikan', icon: Icons.task_alt, onPressed: _save),
          ],
        ),
      ),
    );
  }
}
