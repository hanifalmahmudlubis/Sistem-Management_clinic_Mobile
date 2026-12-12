import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Akun > Privasi: siapa membaca apa, dan batas yang jujur. Isinya sejalan dengan docs/PRIVACY.md.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget heading(String s) => Padding(
      padding: const EdgeInsets.only(top: Gap.xl, bottom: Gap.sm),
      child: Text(s, style: t.titleMedium),
    );
    Widget bullet(String s) => Padding(
      padding: const EdgeInsets.only(bottom: Gap.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(padding: EdgeInsets.only(right: Gap.sm), child: Text('•')),
          Expanded(child: Text(s)),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Privasi')),
      body: SafeArea(
        child: ContentWidth(
          child: ListView(
            padding: const EdgeInsets.all(Gap.lg),
            children: [
              Text('Data Anda dibaca sesedikit mungkin orang, dan hanya yang perlu.', style: t.titleLarge),
              heading('Siapa membaca apa'),
              bullet('Anda: semua data milik Anda (profil, profil kesehatan, janji, rekam medis, tagihan, ulasan).'),
              bullet('Dokter penulis: rekam medis yang ia tulis, dan keluhan serta profil kesehatan Anda hanya selama janji berjalan sampai 24 jam setelah selesai.'),
              bullet('Klinik: nama, nomor telepon, jam, dan status janji di kliniknya, serta tagihan. Klinik tidak membaca rekam medis, keluhan, maupun profil kesehatan.'),
              bullet('Admin KlinikKu: data pendaftaran klinik dan dokter. Admin tidak membaca profil, janji, atau rekam medis pasien.'),
              bullet('Tamu dan pengguna lain: hanya ulasan dengan nama disamarkan (contoh: S*** A***).'),
              heading('Yang perlu Anda ketahui'),
              bullet('Pengelola database (pemilik proyek di Supabase) secara teknis bisa membuka isi database. Data tidak dienkripsi ujung ke ujung.'),
              bullet('Petugas klinik membaca rekam medis hanya bila kunjungan langsung ditautkan ke akun lewat kode pasien yang Anda tunjukkan sendiri.'),
              bullet('Nama pengulas disamarkan, tetapi klinik bisa menebak ulasan berasal dari pasien yang datang pada hari yang sama.'),
              bullet('Daftar klinik "Belum bergabung" berasal dari OpenStreetMap (© kontributor OpenStreetMap, ODbL) dan memuat nama praktik yang sudah publik.'),
              heading('Menghapus akun'),
              const Text(
                'Anda bisa menghapus akun kapan saja. Profil dan kontak Anda dihapus, janji mendatang dibatalkan, dan ulasan dihapus. '
                'Rekam medis tetap tersimpan pada dokter penulisnya dengan nama Anda saat kunjungan, karena dokter wajib menyimpannya; '
                'setelah akun dihapus Anda sendiri tidak bisa lagi membukanya.',
              ),
              const SizedBox(height: Gap.lg),
              OutlinedButton(
                key: const Key('open_delete_account'),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: () => context.push('/akun/hapus'),
                child: const Text('Hapus akun'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
