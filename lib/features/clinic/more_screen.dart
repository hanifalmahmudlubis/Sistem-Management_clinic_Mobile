import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../state/session.dart';

/// Tab Lainnya: fitur klinik yang tidak ada di tab utama.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget tile(String key, IconData icon, String title, String subtitle, String path) => ListTile(
      key: Key(key),
      minVerticalPadding: 12,
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      onTap: () => context.push(path),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Lainnya')),
      body: SafeArea(
        child: ContentWidth(
          child: ListView(
            children: [
              tile('more_check_in', Icons.qr_code_scanner, 'Check-in pasien', 'Pindai atau ketik kode booking', '/mitra/check-in'),
              tile('more_walk_in', Icons.directions_walk, 'Pasien langsung', 'Masukkan pasien tanpa janji ke antrean', '/mitra/pasien-langsung'),
              tile('more_time_off', Icons.event_busy_outlined, 'Cuti dokter', 'Atur cuti dan lihat janji yang bentrok', '/mitra/cuti'),
              tile('more_services', Icons.price_change_outlined, 'Layanan dan tarif', 'Daftar tarif untuk mengisi tagihan', '/mitra/layanan'),
              tile('more_reviews', Icons.reviews_outlined, 'Ulasan pasien', 'Baca ulasan dan balas sekali per ulasan', '/mitra/ulasan'),
              tile('more_report', Icons.bar_chart_outlined, 'Laporan klinik', 'Janji dan pendapatan per dokter, ekspor CSV', '/mitra/laporan'),
              tile('more_status', Icons.local_hospital_outlined, 'Klinik saya', 'Status pendaftaran dan masa izin', '/mitra/status'),
              tile('more_profile', Icons.edit_note, 'Profil klinik', 'Deskripsi dan jam buka', '/mitra/profil'),
              ListTile(
                key: const Key('more_sign_out'),
                minVerticalPadding: 12,
                leading: const Icon(Icons.logout),
                title: const Text('Keluar'),
                onTap: () => context.read<Session>().signOut(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
