import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/doctor_repository.dart';
import '../../models/doctor_work.dart';
import '../../models/record.dart';
import '../auth/auth_widgets.dart';
import 'doctor_widgets.dart';

class _RxRow {
  final name = TextEditingController();
  final dose = TextEditingController();
  final instructions = TextEditingController();

  bool get isEmpty => name.text.isEmpty && dose.text.isEmpty && instructions.text.isEmpty;

  void dispose() {
    name.dispose();
    dose.dispose();
    instructions.dispose();
  }
}

/// Formulir rekam medis (SOAP + resep). Isian hanya hidup di memori layar ini: tidak ada draf yang disimpan ke
/// perangkat, jadi meninggalkan layar sebelum mengirim membuang isian (dengan konfirmasi).
class RecordFormScreen extends StatefulWidget {
  final String appointmentId;
  const RecordFormScreen({super.key, required this.appointmentId});

  @override
  State<RecordFormScreen> createState() => _RecordFormScreenState();
}

class _RecordFormScreenState extends State<RecordFormScreen> {
  final _subjective = TextEditingController();
  final _objective = TextEditingController();
  final _assessment = TextEditingController();
  final _plan = TextEditingController();
  final _note = TextEditingController();
  final List<_RxRow> _rx = [];

  String? _assessmentError;
  final Set<int> _rxNameErrors = {};
  String? _error;
  bool _sent = false;
  String? _patientName;
  String? _allergies;

  @override
  void initState() {
    super.initState();
    _loadPatient();
  }

  /// Nama pasien (dan alerginya) hanya pengingat di atas formulir; bila gagal dimuat, formulir tetap bisa dipakai.
  Future<void> _loadPatient() async {
    try {
      final v = await context.read<DoctorRepository>().patient(widget.appointmentId, DateTime.now());
      if (!mounted) return;
      setState(() {
        _patientName = v.appointment.patientName;
        _allergies = v.health?.allergies?.trim();
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    for (final c in [_subjective, _objective, _assessment, _plan, _note]) {
      c.dispose();
    }
    for (final r in _rx) {
      r.dispose();
    }
    super.dispose();
  }

  bool get _dirty =>
      !_sent &&
      ([_subjective, _objective, _assessment, _plan, _note].any((c) => c.text.isNotEmpty) ||
          _rx.any((r) => !r.isEmpty));

  void _changed() => setState(() => _error = null);

  RecordDraft _draft() => RecordDraft(
    subjective: _subjective.text,
    objective: _objective.text,
    assessment: _assessment.text,
    plan: _plan.text,
    patientNote: _note.text,
    prescriptions: [
      for (final r in _rx) PrescriptionLine(name: r.name.text, dose: r.dose.text, instructions: r.instructions.text),
    ],
  );

  void _addRx() {
    if (_rx.length >= rxMax) return;
    setState(() => _rx.add(_RxRow()));
  }

  void _removeRx(int i) {
    final row = _rx.removeAt(i);
    _rxNameErrors.clear();
    setState(() {});
    // Pengendali dilepas sesudah bingkai berikutnya, saat kolomnya sudah tidak memakainya.
    WidgetsBinding.instance.addPostFrameCallback((_) => row.dispose());
  }

  bool _validate() {
    final noAssessment = _assessment.text.trim().isEmpty;
    final badRows = {
      for (var i = 0; i < _rx.length; i++)
        if (_rx[i].name.text.trim().isEmpty &&
            (_rx[i].dose.text.trim().isNotEmpty || _rx[i].instructions.text.trim().isNotEmpty))
          i,
    };
    setState(() {
      _assessmentError = noAssessment ? 'Diagnosis wajib diisi.' : null;
      _rxNameErrors
        ..clear()
        ..addAll(badRows);
    });
    return !noAssessment && badRows.isEmpty;
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_validate()) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Kirim rekam medis?'),
        content: const Text(
          'Rekam medis tidak bisa diubah setelah dikirim. Koreksi hanya bisa lewat catatan tambahan. '
          'Kunjungan ini akan ditandai selesai.',
        ),
        actions: [
          TextButton(
            key: const Key('cancel_submit'),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Periksa lagi'),
          ),
          FilledButton(
            key: const Key('confirm_submit'),
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Kirim'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<DoctorRepository>().submitRecord(widget.appointmentId, _draft());
    } catch (e) {
      // Isian dipertahankan agar bisa dicoba lagi.
      if (mounted) setState(() => _error = toAppException(e).message);
      return;
    }
    if (!mounted) return;
    setState(() => _sent = true);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Rekam medis terkirim.')));
    context.go('/dokter');
  }

  void _leave() => context.canPop() ? context.pop() : context.go('/dokter');

  Future<void> _tryLeave() async {
    if (!_dirty) return _leave();
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Keluar tanpa mengirim?'),
        content: const Text('Isian belum dikirim dan tidak disimpan di perangkat. Jika keluar, semua isian hilang.'),
        actions: [
          TextButton(
            key: const Key('leave_stay'),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Tetap di sini'),
          ),
          FilledButton(
            key: const Key('leave_confirm'),
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) _leave();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _tryLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Rekam medis'),
          leading: BackButton(onPressed: _tryLeave),
        ),
        body: SafeArea(
          child: ContentWidth(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.lg, Gap.lg, 96),
              children: [
                if (_patientName != null)
                  Card(
                    key: const Key('form_patient'),
                    child: Padding(
                      padding: const EdgeInsets.all(Gap.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_patientName!, style: t.textTheme.titleMedium),
                          if (_allergies != null && _allergies!.isNotEmpty)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.warning_amber_rounded, size: 18, color: t.colorScheme.error),
                                const SizedBox(width: Gap.xs),
                                Expanded(child: Text('Alergi: $_allergies')),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: Gap.lg),
                LimitedField(
                  name: 'f_subjective',
                  controller: _subjective,
                  label: 'Keluhan dan riwayat (S)',
                  helper: 'Apa yang dirasakan pasien dan sejak kapan.',
                  max: recordTextMax,
                  onChanged: (_) => _changed(),
                ),
                LimitedField(
                  name: 'f_objective',
                  controller: _objective,
                  label: 'Hasil pemeriksaan (O)',
                  helper: 'Tanda vital, temuan fisik, hasil pemeriksaan penunjang.',
                  max: recordTextMax,
                  onChanged: (_) => _changed(),
                ),
                LimitedField(
                  name: 'f_assessment',
                  controller: _assessment,
                  label: 'Diagnosis (A) *',
                  helper: 'Wajib diisi.',
                  max: recordTextMax,
                  errorText: _assessmentError,
                  onChanged: (_) {
                    _assessmentError = null;
                    _changed();
                  },
                ),
                LimitedField(
                  name: 'f_plan',
                  controller: _plan,
                  label: 'Rencana (P)',
                  helper: 'Tindakan, anjuran, dan rencana kontrol.',
                  max: recordTextMax,
                  onChanged: (_) => _changed(),
                ),
                Text('Resep', style: t.textTheme.titleMedium),
                const SizedBox(height: Gap.xs),
                const Text('Diagnosis tidak ikut tercetak pada PDF resep.'),
                const SizedBox(height: Gap.sm),
                for (var i = 0; i < _rx.length; i++) _rxCard(context, i),
                OutlinedButton.icon(
                  key: const Key('rx_add'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: _rx.length >= rxMax ? null : _addRx,
                  icon: const Icon(Icons.add),
                  label: Text(_rx.length >= rxMax ? 'Maksimal $rxMax obat' : 'Tambah obat'),
                ),
                const SizedBox(height: Gap.xl),
                LimitedField(
                  name: 'f_patient_note',
                  controller: _note,
                  label: 'Catatan untuk pasien',
                  helper: 'Dibaca pasien di riwayatnya.',
                  max: recordTextMax,
                  onChanged: (_) => _changed(),
                ),
                const Text('Setelah dikirim, rekam medis dikunci.'),
                const SizedBox(height: Gap.md),
                ErrorText(_error),
                PrimaryButton(
                  key: const Key('submit_record'),
                  label: 'Kirim rekam medis',
                  icon: Icons.send_outlined,
                  onPressed: _submit,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(String key, TextEditingController c, String label, int max, {String? error}) => Padding(
    padding: const EdgeInsets.only(bottom: Gap.md),
    child: TextField(
      key: Key(key),
      controller: c,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: false,
      textCapitalization: TextCapitalization.sentences,
      inputFormatters: [RuneLimit(max)],
      onChanged: (_) {
        _rxNameErrors.clear();
        _changed();
      },
      decoration: InputDecoration(
        labelText: label,
        helperText: 'Maks. $max karakter',
        errorText: error,
        errorMaxLines: 2,
      ),
    ),
  );

  Widget _rxCard(BuildContext context, int i) {
    final r = _rx[i];
    return Card(
      margin: const EdgeInsets.only(bottom: Gap.md),
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Obat ${i + 1}', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: Gap.sm),
            _field(
              'rx_name_$i',
              r.name,
              'Nama obat',
              rxNameMax,
              error: _rxNameErrors.contains(i) ? 'Nama obat wajib diisi.' : null,
            ),
            _field('rx_dose_$i', r.dose, 'Dosis', rxDoseMax),
            _field('rx_instr_$i', r.instructions, 'Aturan pakai', rxInstructionsMax),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: Key('rx_remove_$i'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => _removeRx(i),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Hapus baris'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
