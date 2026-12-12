import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/patient_repository.dart';
import '../../models/appointment.dart';
import '../auth/auth_widgets.dart';

/// Tanggal lahir, jenis kelamin, dan alergi (semuanya opsional). Hanya dokter yang menangani janji Anda
/// yang dapat membacanya, selama janji berjalan sampai 24 jam setelah selesai.
class HealthProfileScreen extends StatefulWidget {
  final DateTime Function()? clock;
  const HealthProfileScreen({super.key, this.clock});

  @override
  State<HealthProfileScreen> createState() => _HealthProfileScreenState();
}

class _HealthProfileScreenState extends State<HealthProfileScreen> {
  late Future<HealthProfile> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<PatientRepository>().healthProfile();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profil kesehatan')),
      body: SafeArea(
        child: FutureBuilder<HealthProfile>(
          future: _future,
          builder: (context, snap) => AsyncView<HealthProfile>(
            snapshot: snap,
            onRetry: () => setState(() {
              _future = context.read<PatientRepository>().healthProfile();
            }),
            builder: (context, p) => ContentWidth(child: _Form(initial: p, clock: widget.clock)),
          ),
        ),
      ),
    );
  }
}

class _Form extends StatefulWidget {
  final HealthProfile initial;
  final DateTime Function()? clock;
  const _Form({required this.initial, this.clock});

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> with SubmitMixin<_Form> {
  late final TextEditingController _allergies = TextEditingController(text: widget.initial.allergies ?? '');
  DateTime? _birth;
  String? _gender;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _birth = widget.initial.birthDate;
    _gender = widget.initial.gender;
  }

  @override
  void dispose() {
    _allergies.dispose();
    super.dispose();
  }

  Future<void> _pickBirth() async {
    final today = wibDay((widget.clock ?? DateTime.now)());
    final picked = await showDatePicker(
      context: context,
      initialDate: _birth ?? DateTime(today.year - 30, 1, 1),
      firstDate: DateTime(1900),
      lastDate: DateTime(today.year, today.month, today.day),
      helpText: 'Tanggal lahir',
    );
    if (picked != null) {
      setState(() {
        _birth = DateTime.utc(picked.year, picked.month, picked.day);
        _saved = false;
      });
    }
  }

  Future<void> _save() async {
    final repo = context.read<PatientRepository>();
    await submit(() async {
      await repo.saveHealthProfile(HealthProfile(birthDate: _birth, gender: _gender, allergies: _allergies.text));
      if (mounted) setState(() => _saved = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(Gap.lg),
      children: [
        Text('Semua isian opsional. Dokter yang menangani janji Anda dapat membacanya agar pemeriksaan lebih aman.', style: t.textTheme.bodyMedium),
        const SizedBox(height: Gap.xl),
        Text('Tanggal lahir', style: t.textTheme.titleMedium),
        const SizedBox(height: Gap.sm),
        Wrap(
          spacing: Gap.sm,
          runSpacing: Gap.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              key: const Key('birth'),
              onPressed: busy ? null : _pickBirth,
              icon: const Icon(Icons.cake_outlined),
              label: Text(_birth == null ? 'Pilih tanggal lahir' : formatDay(_birth!)),
            ),
            if (_birth != null)
              TextButton(
                key: const Key('birth-clear'),
                onPressed: busy ? null : () => setState(() {
                  _birth = null;
                  _saved = false;
                }),
                child: const Text('Hapus'),
              ),
          ],
        ),
        const SizedBox(height: Gap.xl),
        Text('Jenis kelamin', style: t.textTheme.titleMedium),
        const SizedBox(height: Gap.sm),
        Wrap(
          spacing: Gap.sm,
          runSpacing: Gap.sm,
          children: [
            for (final (value, label) in [('L', 'Laki-laki'), ('P', 'Perempuan')])
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: ChoiceChip(
                  key: Key('gender-$value'),
                  label: Text(label),
                  selected: _gender == value,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: busy
                      ? null
                      : (on) => setState(() {
                          _gender = on ? value : null;
                          _saved = false;
                        }),
                ),
              ),
          ],
        ),
        const SizedBox(height: Gap.xl),
        TextField(
          key: const Key('allergies'),
          controller: _allergies,
          maxLength: 500,
          maxLines: 4,
          minLines: 2,
          enabled: !busy,
          onChanged: (_) => _saved = false,
          decoration: const InputDecoration(labelText: 'Alergi (obat, makanan, dll.)'),
        ),
        const SizedBox(height: Gap.md),
        ErrorText(error),
        if (_saved)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.md),
            child: Text('Tersimpan.', key: const Key('saved'), style: TextStyle(color: t.colorScheme.tertiary, fontWeight: FontWeight.w700)),
          ),
        PrimaryButton(key: const Key('save'), label: 'Simpan', busy: busy, onPressed: _save),
      ],
    );
  }
}
