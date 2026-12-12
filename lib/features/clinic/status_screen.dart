import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/clinic_repository.dart';
import '../../models/partner.dart';
import '../../state/session.dart';
import 'partner_widgets.dart';

/// Status pendaftaran klinik, alasan dari admin, dan peringatan masa izin.
class ClinicStatusScreen extends StatefulWidget {
  /// Hanya untuk tes; bawaannya waktu perangkat.
  final DateTime Function()? clock;
  const ClinicStatusScreen({super.key, this.clock});

  @override
  State<ClinicStatusScreen> createState() => _ClinicStatusScreenState();
}

class _ClinicStatusScreenState extends State<ClinicStatusScreen> {
  late Future<OwnClinic?> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<ClinicRepository>().myClinic();
  }

  void _reload() {
    final next = context.read<ClinicRepository>().myClinic();
    setState(() {
      _future = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PartnerScaffold(
      title: 'Klinik saya',
      body: FutureBuilder<OwnClinic?>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.done && !snap.hasError && snap.data == null) {
            return MessageView(
              icon: Icons.local_hospital_outlined,
              title: 'Belum ada pendaftaran klinik',
              message: 'Daftarkan klinik Anda. Admin KlinikKu memeriksa izin sebelum klinik tampil untuk pasien.',
              actionLabel: 'Daftarkan klinik',
              onAction: () => context.go('/mitra/mulai'),
            );
          }
          return AsyncView<OwnClinic?>(snapshot: snap, onRetry: _reload, builder: (context, c) => _body(context, c!));
        },
      ),
    );
  }

  Widget _body(BuildContext context, OwnClinic c) {
    final t = Theme.of(context);
    final now = (widget.clock ?? DateTime.now)();
    final days = c.licenseExpiresOn == null ? null : daysUntilWib(c.licenseExpiresOn!, now);
    final live = c.status == ClinicStatus.approved || c.status == ClinicStatus.suspended;
    final showReason = c.statusReason != null &&
        (c.status == ClinicStatus.needsRevision || c.status == ClinicStatus.rejected || c.status == ClinicStatus.suspended);
    final change = c.lastChange;

    return PartnerList(
      children: [
        Text(c.name ?? 'Klinik Anda', style: t.textTheme.headlineSmall),
        const SizedBox(height: Gap.sm),
        Align(alignment: Alignment.centerLeft, child: clinicStatusLabel(c.status)),
        const SizedBox(height: Gap.md),
        Text(_explain(c.status), style: t.textTheme.bodyLarge),
        if (showReason) ReasonCard(reason: c.statusReason!),
        if (live && days != null && days < 0)
          const ReasonCard(
            title: 'Izin klinik sudah kedaluwarsa',
            reason: 'Klinik tidak bisa menerima janji baru. Ajukan perubahan masa berlaku izin dari halaman profil.',
          )
        else if (live && days != null && days <= licenseWarningDays)
          ReasonCard(
            title: 'Izin klinik berakhir dalam $days hari',
            reason: 'Perpanjang izin dan ajukan perubahan masa berlakunya agar klinik tetap bisa menerima janji.',
          ),
        if (change != null && change.pending)
          const Padding(
            padding: EdgeInsets.only(top: Gap.sm),
            child: Text('Usulan perubahan data menunggu pemeriksaan admin.'),
          )
        else if (change != null && change.status == 'rejected' && change.reason != null)
          ReasonCard(title: 'Usulan perubahan ditolak', reason: change.reason!),
        const SizedBox(height: Gap.xl),
        if (c.status.editable)
          PrimaryButton(
            key: const Key('continue'),
            label: 'Lanjutkan pendaftaran',
            onPressed: () async => context.go('/mitra/mulai'),
          ),
        if (c.status == ClinicStatus.approved) ...[
          PrimaryButton(
            key: const Key('operations'),
            label: 'Operasional hari ini',
            onPressed: () async => context.go('/mitra/hari-ini'),
          ),
          const SizedBox(height: Gap.sm),
          OutlinedButton(
            key: const Key('doctors'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: () => context.go('/mitra/dokter'),
            child: const Text('Kelola dokter'),
          ),
          const SizedBox(height: Gap.sm),
        ],
        if (live)
          OutlinedButton(
            key: const Key('profile'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: () => context.go('/mitra/profil'),
            child: const Text('Profil klinik'),
          ),
        const SizedBox(height: Gap.sm),
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _reload,
          child: const Text('Muat ulang status'),
        ),
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => context.read<Session>().signOut(),
          child: const Text('Keluar'),
        ),
      ],
    );
  }

  String _explain(ClinicStatus s) => switch (s) {
    ClinicStatus.draft => 'Pendaftaran belum dikirim. Lengkapi tiga langkah lalu kirim pengajuan.',
    ClinicStatus.submitted => 'Admin sedang memeriksa izin, NIB, SIP, dan menelepon klinik lewat nomor dari sumber lain.',
    ClinicStatus.needsRevision => 'Admin meminta perbaikan. Ubah data yang diminta lalu kirim ulang.',
    ClinicStatus.approved => 'Klinik tampil untuk pasien dan bisa menerima janji selama izinnya berlaku.',
    ClinicStatus.rejected => 'Pendaftaran ditolak dan tidak bisa diajukan ulang dengan akun ini.',
    ClinicStatus.suspended => 'Klinik disembunyikan dari pasien sampai admin mengaktifkannya kembali.',
  };
}
