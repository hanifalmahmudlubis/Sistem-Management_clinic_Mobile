import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/reminders.dart';
import '../../core/widgets.dart';
import '../../data/patient_repository.dart';
import '../../models/account.dart';
import '../../state/booking_draft.dart';
import '../../state/session.dart';
import '../shell/tab_pages.dart';

class AccountTab extends StatelessWidget {
  const AccountTab({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    if (session.stage != SessionStage.ready) {
      return const AccountGatedTab(
        title: 'Akun',
        guestTitle: 'Masuk ke KlinikKu',
        guestMessage:
            'Masuk untuk membuat janji, melihat riwayat, dan mengelola data Anda.',
        signedInMessage: '',
        location: '/akun',
        icon: Icons.person_outline,
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Akun')),
      body: SafeArea(
        child: ContentWidth(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                session.account?.fullName ?? session.email ?? '',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (session.email != null) Text(session.email!),
              const SizedBox(height: 16),
              if (session.role == Role.user && !session.viaPassword) ...[
                ListTile(
                  key: const Key('health_profile'),
                  leading: const Icon(Icons.favorite_border),
                  title: const Text('Profil kesehatan'),
                  subtitle: const Text('Tanggal lahir, jenis kelamin, alergi'),
                  onTap: () => context.push('/akun/kesehatan'),
                ),
                const _NotificationsTile(),
                ListTile(
                  key: const Key('favorites'),
                  leading: const Icon(Icons.favorite),
                  title: const Text('Favorit'),
                  subtitle: const Text('Klinik yang Anda simpan'),
                  onTap: () => context.push('/akun/favorit'),
                ),
                const _ReminderNote(),
                ListTile(
                  key: const Key('patient_code'),
                  leading: const Icon(Icons.qr_code_2),
                  title: const Text('Kode pasien'),
                  subtitle: const Text('Untuk berobat langsung tanpa janji'),
                  onTap: () => context.push('/akun/kode-pasien'),
                ),
                const SizedBox(height: 16),
              ],
              ..._partnerLinks(context, session),
              ListTile(
                key: const Key('privacy'),
                leading: const Icon(Icons.privacy_tip_outlined),
                title: const Text('Privasi'),
                subtitle: const Text('Siapa membaca data Anda'),
                onTap: () => context.push('/akun/privasi'),
              ),
              ListTile(
                key: const Key('delete_account'),
                leading: const Icon(Icons.delete_outline),
                title: const Text('Hapus akun'),
                subtitle: const Text('Hapus akun dan data pribadi Anda'),
                onTap: () => context.push('/akun/hapus'),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () {
                  context.read<BookingDraft>().clear(); // pilihan janji tidak tertinggal di perangkat bersama
                  session.signOut();
                },
                child: const Text('Keluar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pintu masuk mitra di tab Akun: klinik (atau calon klinik) dan dokter yang belum terhubung.
List<Widget> _partnerLinks(BuildContext context, Session session) {
  final role = session.role;
  final isClinicPath = role == Role.clinic || (role == Role.user && session.viaPassword);
  return [
    if (role == Role.admin)
      ListTile(
        key: const Key('admin_panel'),
        leading: const Icon(Icons.admin_panel_settings_outlined),
        title: const Text('Panel admin'),
        subtitle: const Text('Periksa klinik dan dokter, lihat log'),
        onTap: () => context.go('/admin'),
      ),
    if (isClinicPath)
      ListTile(
        key: const Key('my_clinic'),
        leading: const Icon(Icons.local_hospital_outlined),
        title: const Text('Klinik saya'),
        subtitle: const Text('Pendaftaran, status, profil, dan dokter'),
        onTap: () => context.go('/mitra/status'),
      ),
    if (role == Role.clinic)
      ListTile(
        key: const Key('clinic_ops'),
        leading: const Icon(Icons.today_outlined),
        title: const Text('Operasional hari ini'),
        subtitle: const Text('Antrean, check-in, kalender, dan tagihan'),
        onTap: () => context.go('/mitra/hari-ini'),
      ),
    if (role == Role.doctor)
      ListTile(
        key: const Key('doctor_workspace'),
        leading: const Icon(Icons.medical_services_outlined),
        title: const Text('Ruang kerja dokter'),
        subtitle: const Text('Antrean, rekam medis, arsip, dan jadwal'),
        onTap: () => context.go('/dokter'),
      ),
    if (role == Role.user && session.viaPassword)
      ListTile(
        key: const Key('doctor_invite'),
        leading: const Icon(Icons.medical_services_outlined),
        title: const Text('Saya dokter'),
        subtitle: const Text('Masukkan kode undangan dari klinik'),
        onTap: () => context.go('/undangan-dokter'),
      ),
    if (isClinicPath || role == Role.admin || role == Role.doctor) const SizedBox(height: 16),
  ];
}

/// Pemberitahuan dengan jumlah yang belum dibaca. Gagal memuat jumlah tidak mengganggu: tile tetap bisa dibuka.
class _NotificationsTile extends StatefulWidget {
  const _NotificationsTile();

  @override
  State<_NotificationsTile> createState() => _NotificationsTileState();
}

class _NotificationsTileState extends State<_NotificationsTile> {
  late Future<int> _unread;

  @override
  void initState() {
    super.initState();
    _unread = _load();
  }

  Future<int> _load() async {
    try {
      return await context.read<PatientRepository>().unreadNotificationCount();
    } catch (_) {
      return 0;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<int>(
    future: _unread,
    builder: (context, snap) {
      final n = snap.data ?? 0;
      return ListTile(
        key: const Key('notifications'),
        leading: Badge(
          isLabelVisible: n > 0,
          label: Text('$n', key: const Key('unread-badge')),
          child: const Icon(Icons.notifications_outlined),
        ),
        title: const Text('Pemberitahuan'),
        subtitle: Text(n > 0 ? '$n belum dibaca' : 'Kabar dari klinik'),
        onTap: () async {
          await context.push('/akun/pemberitahuan');
          if (mounted) setState(() => _unread = _load());
        },
      );
    },
  );
}

/// Di web pengingat janji tidak aktif; katakan terus terang agar pengguna tidak mengira akan diingatkan.
class _ReminderNote extends StatelessWidget {
  const _ReminderNote();

  @override
  Widget build(BuildContext context) {
    final scheduler = context.read<ReminderScheduler?>();
    if (scheduler == null || scheduler.supported) return const SizedBox.shrink();
    return const ListTile(
      key: Key('reminders-unavailable'),
      leading: Icon(Icons.notifications_off_outlined),
      title: Text('Pengingat janji tidak aktif'),
      subtitle: Text('Di versi web, pengingat sebelum jam janji tidak tersedia. Pasang aplikasi Android atau iOS untuk menerimanya, dan cek status janji di tab Janji.'),
    );
  }
}
