import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../../state/session.dart';

/// Akun yang login tapi belum terhubung ke klinik: gabung dengan kode atau buat klinik.
class NoClinicScreen extends StatefulWidget {
  const NoClinicScreen({super.key});

  @override
  State<NoClinicScreen> createState() => _NoClinicScreenState();
}

class _NoClinicScreenState extends State<NoClinicScreen> {
  final _code = TextEditingController();
  final _clinicName = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    _clinicName.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final user = session.user;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hubungkan ke klinik'),
        actions: [IconButton(tooltip: 'Keluar', onPressed: session.signOut, icon: const Icon(Icons.logout))],
      ),
      body: user == null
          ? EmptyView(
              icon: Icons.person_off_outlined,
              title: 'Profil tidak ditemukan',
              message: 'Data akun belum lengkap. Silakan keluar lalu daftar ulang.',
              action: FilledButton(onPressed: session.signOut, child: const Text('Keluar')),
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text('Halo, ${user.name}', style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 6),
                const Text('Akun Anda belum terhubung ke klinik mana pun.'),
                const SectionTitle('Gabung dengan kode klinik', inset: false),
                TextField(
                  controller: _code,
                  maxLength: 6,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Kode klinik', prefixIcon: Icon(Icons.qr_code_2), counterText: ''),
                ),
                const SizedBox(height: 10),
                LoadingButton(
                  label: 'Gabung',
                  icon: Icons.group_add_outlined,
                  onPressed: () async {
                    final err = V.clinicCode(_code.text);
                    if (err != null) return showSnack(context, err, error: true);
                    await runAction(context, () => session.auth.joinClinic(user, _code.text));
                  },
                ),
                const SectionTitle('Atau buat klinik baru', inset: false),
                TextField(
                  controller: _clinicName,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Nama klinik', prefixIcon: Icon(Icons.add_business_outlined)),
                ),
                const SizedBox(height: 10),
                LoadingButton(
                  label: 'Buat klinik',
                  icon: Icons.storefront,
                  onPressed: () async {
                    final err = V.required(_clinicName.text, 'Nama klinik');
                    if (err != null) return showSnack(context, err, error: true);
                    await runAction(context, () => session.auth.createClinic(uid: user.uid, clinicName: _clinicName.text));
                  },
                ),
              ],
            ),
    );
  }
}
