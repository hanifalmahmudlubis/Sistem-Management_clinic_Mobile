import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';

/// Tambah pasien walk-in atau ubah data pasien. Saat tambah, mengembalikan [Patient] baru lewat pop.
class PatientFormScreen extends StatefulWidget {
  const PatientFormScreen({super.key, this.patient});
  final Patient? patient;

  @override
  State<PatientFormScreen> createState() => _PatientFormScreenState();
}

class _PatientFormScreenState extends State<PatientFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.patient?.name);
  late final _phone = TextEditingController(text: widget.patient?.phone);
  late final _address = TextEditingController(text: widget.patient?.address);
  late String _gender = widget.patient?.gender ?? '';
  late DateTime? _birth = widget.patient?.birthDate;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final repo = context.read<Session>().repo!;
    final nav = Navigator.of(context);
    final data = Patient(
      id: widget.patient?.id ?? '',
      mrn: widget.patient?.mrn ?? '',
      name: _name.text.trim(),
      phone: _phone.text.trim(),
      address: _address.text.trim(),
      gender: _gender,
      birthDate: _birth,
      userId: widget.patient?.userId,
    );
    Patient? created;
    final ok = await runAction(context, () async {
      if (widget.patient == null) {
        created = await repo.addPatient(data);
      } else {
        await repo.updatePatient(data);
      }
    }, success: 'Data pasien disimpan');
    if (ok) nav.pop(created);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.patient == null ? 'Pasien Baru' : 'Ubah Pasien')),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nama lengkap', prefixIcon: Icon(Icons.person_outline)),
            validator: (v) => V.required(v, 'Nama'),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Telepon (opsional)', prefixIcon: Icon(Icons.phone_outlined)),
            validator: V.optionalPhone,
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: _gender.isEmpty ? null : _gender,
            decoration: const InputDecoration(labelText: 'Jenis kelamin', prefixIcon: Icon(Icons.wc)),
            items: [for (final e in genders.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) => setState(() => _gender = v ?? ''),
          ),
          const SizedBox(height: 14),
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
            ),
            leading: const Icon(Icons.cake_outlined),
            title: const Text('Tanggal lahir'),
            subtitle: Text(_birth == null ? 'Belum diisi' : shortDate(_birth!)),
            trailing: const Icon(Icons.edit_calendar),
            onTap: () async {
              final d = await pickBirthDate(context, _birth);
              if (d != null) setState(() => _birth = d);
            },
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _address,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Alamat (opsional)', prefixIcon: Icon(Icons.home_outlined)),
          ),
          const SizedBox(height: 24),
          LoadingButton(label: 'Simpan', onPressed: _save),
        ],
      ),
    ),
  );
}
