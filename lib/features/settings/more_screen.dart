import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/logic.dart';
import '../../core/widgets.dart';
import '../../state/session.dart';
import '../doctors/doctors_screen.dart';
import 'clinic_settings_screen.dart';
import 'members_screen.dart';
import 'profile_screen.dart';
import 'services_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final user = s.user!;
    final manager = user.isManager;
    Widget tile(IconData icon, String title, String subtitle, Widget page) => Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: ListTile(
        leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => push(context, page),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Lainnya')),
      body: ListView(
        children: [
          Card(
            margin: const EdgeInsets.all(16),
            child: ListTile(
              leading: InitialsAvatar(user.name),
              title: Text(user.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${Roles.labels[user.role]} · ${s.clinic!.name}'),
              onTap: () => push(context, const ProfileScreen(standalone: true)),
            ),
          ),
          tile(
            Icons.medical_services_outlined,
            'Dokter & Jadwal',
            manager ? 'Kelola dokter, tarif, jadwal praktik' : 'Lihat jadwal dokter',
            const DoctorsScreen(),
          ),
          if (manager) ...[
            tile(Icons.inventory_2_outlined, 'Layanan & Tarif', 'Daftar tindakan dan harga', const ServicesScreen()),
            tile(Icons.badge_outlined, 'Anggota & Role', 'Atur akses staf klinik', const MembersScreen()),
            tile(Icons.tune, 'Pengaturan Klinik', 'Profil, jam buka, warna tema, kode klinik', const ClinicSettingsScreen()),
          ],
          tile(Icons.person_outline, 'Profil Saya', 'Ubah data diri', const ProfileScreen(standalone: true)),
          Padding(
            padding: const EdgeInsets.all(16),
            child: OutlinedButton.icon(
              onPressed: () async {
                if (await confirm(context, title: 'Keluar?', message: 'Anda perlu masuk lagi untuk menggunakan aplikasi.', ok: 'Keluar')) {
                  await s.signOut();
                }
              },
              icon: const Icon(Icons.logout),
              label: const Text('Keluar'),
            ),
          ),
        ],
      ),
    );
  }
}
