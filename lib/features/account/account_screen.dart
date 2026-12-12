import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/reminders.dart';
import '../../core/theme.dart';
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
            padding: const EdgeInsets.all(Gap.edge),
            children: [
              _ProfileHeader(name: session.account?.fullName ?? session.email ?? '', email: session.email),
              const SizedBox(height: Gap.xl),
              if (session.role == Role.user && !session.viaPassword) ...[
                const SectionHeader('Data dan kesehatan'),
                const SizedBox(height: Gap.sm),
                _Group(children: [
                  ListTile(
                    key: const Key('health_profile'),
                    leading: const Icon(Icons.favorite_border),
                    title: const Text('Profil kesehatan'),
                    subtitle: const Text('Tanggal lahir, jenis kelamin, alergi'),
                    trailing: const _Chevron(),
                    onTap: () => context.push('/akun/kesehatan'),
                  ),
                  const _NotificationsTile(),
                  ListTile(
                    key: const Key('favorites'),
                    leading: const Icon(Icons.favorite),
                    title: const Text('Favorit'),
                    subtitle: const Text('Klinik yang Anda simpan'),
                    trailing: const _Chevron(),
                    onTap: () => context.push('/akun/favorit'),
                  ),
                  ListTile(
                    key: const Key('patient_code'),
                    leading: const Icon(Icons.qr_code_2),
                    title: const Text('Kode pasien'),
                    subtitle: const Text('Untuk berobat langsung tanpa janji'),
                    trailing: const _Chevron(),
                    onTap: () => context.push('/akun/kode-pasien'),
                  ),
                ]),
                const _ReminderNote(),
                const SizedBox(height: Gap.xl),
              ],
              ..._partnerLinks(context, session),
              const SectionHeader('Privasi dan akun'),
              const SizedBox(height: Gap.sm),
              _Group(children: [
                ListTile(
                  key: const Key('privacy'),
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: const Text('Privasi'),
                  subtitle: const Text('Siapa membaca data Anda'),
                  trailing: const _Chevron(),
                  onTap: () => context.push('/akun/privasi'),
                ),
              ]),
              const SizedBox(height: Gap.xl),
              _Group(children: [
                Builder(builder: (context) {
                  final danger = Theme.of(context).colorScheme.error;
                  return ListTile(
                    key: const Key('delete_account'),
                    leading: Icon(Icons.delete_outline, color: danger),
                    iconColor: danger,
                    title: Text('Hapus akun', style: TextStyle(color: danger, fontWeight: FontWeight.w700)),
                    subtitle: const Text('Hapus akun dan data pribadi Anda'),
                    trailing: Icon(Icons.chevron_right, color: danger),
                    onTap: () => context.push('/akun/hapus'),
                  );
                }),
              ]),
              const SizedBox(height: Gap.xl),
              OutlinedButton.icon(
                onPressed: () {
                  context.read<BookingDraft>().clear(); // pilihan janji tidak tertinggal di perangkat bersama
                  session.signOut();
                },
                icon: const Icon(Icons.logout),
                label: const Text('Keluar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chevron extends StatelessWidget {
  const _Chevron();

  @override
  Widget build(BuildContext context) =>
      Icon(Icons.chevron_right, color: Theme.of(context).colorScheme.onSurfaceVariant);
}

/// Kelompok pengaturan dalam satu kartu, dipisah garis tipis.
class _Group extends StatelessWidget {
  final List<Widget> children;
  const _Group({required this.children});

  @override
  Widget build(BuildContext context) {
    final shown = [for (final c in children) if (c is! SizedBox) c];
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) const Divider(indent: Gap.lg, endIndent: Gap.lg),
            shown[i],
          ],
        ],
      ),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  final String name;
  final String? email;
  const _ProfileHeader({required this.name, required this.email});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return AppCard(
      child: Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: t.colorScheme.primaryContainer,
            child: Text(
              initialsOf(name),
              style: t.textTheme.titleMedium?.copyWith(color: t.colorScheme.onPrimaryContainer, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: t.textTheme.titleLarge),
                if (email != null && email != name) Text(email!, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pintu masuk mitra di tab Akun: klinik (atau calon klinik) dan dokter yang belum terhubung.
List<Widget> _partnerLinks(BuildContext context, Session session) {
  final role = session.role;
  final isClinicPath = role == Role.clinic || (role == Role.user && session.viaPassword);
  final tiles = <Widget>[
    if (role == Role.admin)
      ListTile(
        key: const Key('admin_panel'),
        leading: const Icon(Icons.admin_panel_settings_outlined),
        title: const Text('Panel admin'),
        subtitle: const Text('Periksa klinik dan dokter, lihat log'),
        trailing: const _Chevron(),
        onTap: () => context.go('/admin'),
      ),
    if (isClinicPath)
      ListTile(
        key: const Key('my_clinic'),
        leading: const Icon(Icons.local_hospital_outlined),
        title: const Text('Klinik saya'),
        subtitle: const Text('Pendaftaran, status, profil, dan dokter'),
        trailing: const _Chevron(),
        onTap: () => context.go('/mitra/status'),
      ),
    if (role == Role.clinic)
      ListTile(
        key: const Key('clinic_ops'),
        leading: const Icon(Icons.today_outlined),
        title: const Text('Operasional hari ini'),
        subtitle: const Text('Antrean, check-in, kalender, dan tagihan'),
        trailing: const _Chevron(),
        onTap: () => context.go('/mitra/hari-ini'),
      ),
    if (role == Role.doctor)
      ListTile(
        key: const Key('doctor_workspace'),
        leading: const Icon(Icons.medical_services_outlined),
        title: const Text('Ruang kerja dokter'),
        subtitle: const Text('Antrean, rekam medis, arsip, dan jadwal'),
        trailing: const _Chevron(),
        onTap: () => context.go('/dokter'),
      ),
    if (role == Role.user && session.viaPassword)
      ListTile(
        key: const Key('doctor_invite'),
        leading: const Icon(Icons.medical_services_outlined),
        title: const Text('Saya dokter'),
        subtitle: const Text('Masukkan kode undangan dari klinik'),
        trailing: const _Chevron(),
        onTap: () => context.go('/undangan-dokter'),
      ),
  ];
  if (tiles.isEmpty) return const [];
  return [
    const SectionHeader('Mitra'),
    const SizedBox(height: Gap.sm),
    _Group(children: tiles),
    const SizedBox(height: Gap.xl),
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
        trailing: const _Chevron(),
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
    return const Padding(
      padding: EdgeInsets.only(top: Gap.md),
      child: Column(
        key: Key('reminders-unavailable'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Pengingat janji tidak aktif', style: TextStyle(fontWeight: FontWeight.w700)),
          SizedBox(height: Gap.xs),
          InfoPanel(
            'Di versi web, pengingat sebelum jam janji tidak tersedia. Pasang aplikasi Android atau iOS untuk menerimanya, dan cek status janji di tab Janji.',
            icon: Icons.notifications_off_outlined,
          ),
        ],
      ),
    );
  }
}
