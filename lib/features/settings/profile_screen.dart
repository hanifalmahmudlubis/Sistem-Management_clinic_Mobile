import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/logic.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';

/// Profil sendiri. [standalone] = dibuka sebagai halaman (bukan tab), jadi tanpa tombol keluar.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.standalone = false});
  final bool standalone;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final AppUser _u = context.read<Session>().user!;
  late final _name = TextEditingController(text: _u.name);
  late final _phone = TextEditingController(text: _u.phone);
  late final _address = TextEditingController(text: _u.address);
  late String _gender = _u.gender;
  late DateTime? _birth = _u.birthDate;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final s = context.read<Session>();
    final u = s.user!;
    final updated = AppUser(
      uid: u.uid,
      name: _name.text.trim(),
      email: u.email,
      phone: _phone.text.trim(),
      address: _address.text.trim(),
      gender: _gender,
      role: u.role,
      clinicId: u.clinicId,
      birthDate: _birth,
    );
    await runAction(context, () => s.auth.updateProfile(updated), success: 'Profil disimpan');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final u = s.user!;
    return Scaffold(
      appBar: AppBar(title: const Text('Profil Saya')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(child: InitialsAvatar(u.name, radius: 40)),
            const SizedBox(height: 8),
            Center(child: Text(u.email)),
            Center(child: Text('${Roles.labels[u.role]} · ${s.clinic?.name ?? ''}', style: Theme.of(context).textTheme.bodySmall)),
            const SizedBox(height: 20),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nama lengkap'),
              validator: (v) => V.required(v, 'Nama'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Telepon'),
              validator: V.optionalPhone,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _gender.isEmpty ? null : _gender,
              decoration: const InputDecoration(labelText: 'Jenis kelamin'),
              items: [for (final e in genders.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() => _gender = v ?? ''),
            ),
            const SizedBox(height: 14),
            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
              ),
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
              decoration: const InputDecoration(labelText: 'Alamat'),
            ),
            const SizedBox(height: 24),
            LoadingButton(label: 'Simpan profil', onPressed: _save),
            if (!widget.standalone) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  if (await confirm(
                    context,
                    title: 'Keluar?',
                    message: 'Anda perlu masuk lagi untuk menggunakan aplikasi.',
                    ok: 'Keluar',
                  )) {
                    await s.signOut();
                  }
                },
                icon: const Icon(Icons.logout),
                label: const Text('Keluar'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
