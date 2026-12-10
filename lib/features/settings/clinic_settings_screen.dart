import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import '../../state/session.dart';

/// Pengaturan white-label: profil klinik, jam buka, durasi slot, warna tema, kode klinik.
class ClinicSettingsScreen extends StatefulWidget {
  const ClinicSettingsScreen({super.key});

  @override
  State<ClinicSettingsScreen> createState() => _ClinicSettingsScreenState();
}

class _ClinicSettingsScreenState extends State<ClinicSettingsScreen> {
  final _form = GlobalKey<FormState>();
  late final Clinic _c = context.read<Session>().clinic!;
  late final _name = TextEditingController(text: _c.name);
  late final _address = TextEditingController(text: _c.address);
  late final _phone = TextEditingController(text: _c.phone);
  late final _email = TextEditingController(text: _c.email);
  late final _desc = TextEditingController(text: _c.description);
  late final _hours = TextEditingController(text: _c.openingHours);
  late int _slot = _c.slotMinutes;
  late int _color = clinicColors.containsKey(_c.colorValue) ? _c.colorValue : Clinic.defaultColor;

  @override
  void dispose() {
    for (final c in [_name, _address, _phone, _email, _desc, _hours]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final repo = context.read<Session>().repo!;
    final updated = Clinic(
      id: _c.id,
      name: _name.text.trim(),
      address: _address.text.trim(),
      phone: _phone.text.trim(),
      email: _email.text.trim(),
      description: _desc.text.trim(),
      openingHours: _hours.text.trim(),
      code: _c.code,
      ownerId: _c.ownerId,
      slotMinutes: _slot,
      colorValue: _color,
    );
    await runAction(context, () => repo.updateClinic(updated), success: 'Pengaturan disimpan');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final code = s.clinic!.code;
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan Klinik')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: t.colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text('Kode klinik', style: TextStyle(color: t.colorScheme.onPrimaryContainer)),
                    SelectableText(
                      code,
                      style: t.textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 6,
                        color: t.colorScheme.onPrimaryContainer,
                      ),
                    ),
                    Text('Bagikan ke staf & pasien untuk mendaftar', style: TextStyle(color: t.colorScheme.onPrimaryContainer)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: code));
                            if (context.mounted) showSnack(context, 'Kode disalin');
                          },
                          icon: const Icon(Icons.copy),
                          label: const Text('Salin'),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            if (!await confirm(
                              context,
                              title: 'Buat kode baru?',
                              message: 'Kode lama tidak bisa dipakai lagi untuk mendaftar. Anggota yang sudah bergabung tidak terpengaruh.',
                            )) {
                              return;
                            }
                            if (context.mounted) await runAction(context, () => s.repo!.regenerateCode(code), success: 'Kode baru dibuat');
                          },
                          icon: const Icon(Icons.refresh),
                          label: const Text('Kode baru'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SectionTitle('Profil klinik', inset: false),
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Nama klinik'),
              validator: (v) => V.required(v, 'Nama klinik'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _address,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Alamat'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Telepon / WhatsApp'),
              validator: V.optionalPhone,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _hours,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Jam operasional', hintText: 'Senin–Jumat 08.00–20.00, Sabtu 08.00–14.00'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _desc,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Deskripsi / layanan unggulan'),
            ),
            const SectionTitle('Janji temu', inset: false),
            DropdownButtonFormField<int>(
              initialValue: _slot,
              decoration: const InputDecoration(labelText: 'Durasi per slot'),
              items: [
                for (final m in const [10, 15, 20, 30, 45, 60]) DropdownMenuItem(value: m, child: Text('$m menit')),
              ],
              onChanged: (v) => setState(() => _slot = v ?? 30),
            ),
            const SectionTitle('Warna tema aplikasi', inset: false),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final e in clinicColors.entries)
                  Semantics(
                    button: true,
                    selected: _color == e.key,
                    label: 'Warna ${e.value}',
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() => _color = e.key),
                      child: CircleAvatar(
                        radius: 24,
                        backgroundColor: Color(e.key),
                        child: _color == e.key ? const Icon(Icons.check, color: Colors.white) : null,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Terpilih: ${clinicColors[_color]}', style: t.textTheme.bodySmall),
            const SizedBox(height: 24),
            LoadingButton(label: 'Simpan pengaturan', onPressed: _save),
          ],
        ),
      ),
    );
  }
}
