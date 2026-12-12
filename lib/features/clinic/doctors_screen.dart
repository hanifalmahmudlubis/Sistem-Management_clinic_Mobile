import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/clinic_repository.dart';
import '../../models/partner.dart';
import 'partner_widgets.dart';

/// Daftar dokter klinik: status pemeriksaan admin, kode undangan, jadwal, dan aktif/nonaktif.
class DoctorsScreen extends StatefulWidget {
  const DoctorsScreen({super.key});

  @override
  State<DoctorsScreen> createState() => _DoctorsScreenState();
}

class _DoctorsScreenState extends State<DoctorsScreen> {
  late Future<List<StaffDoctor>> _future;
  bool _working = false;

  /// Dokter `pending` yang masih punya janji mendatang: dulu sudah disetujui lalu nama/SIP-nya diubah.
  /// (Dokter yang belum pernah disetujui belum bisa dipesan, jadi tidak punya janji.)
  Set<String> _recheck = {};

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<StaffDoctor>> _load() async {
    final repo = context.read<ClinicRepository>();
    final c = await repo.myClinic();
    if (c == null || c.status != ClinicStatus.approved) {
      throw const AppException('forbidden', 'Dokter hanya bisa dikelola setelah klinik disetujui admin.');
    }
    final list = await repo.doctors(c.id);
    final recheck = <String>{};
    for (final d in list) {
      if (d.status == DoctorStatus.pending && await repo.hasUpcomingAppointments(d.id)) recheck.add(d.id);
    }
    _recheck = recheck;
    return list;
  }

  void _reload() {
    final next = _load();
    setState(() {
      _future = next;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(toAppException(e).message)));
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _invite(StaffDoctor d) => _run(() async {
    final code = await context.read<ClinicRepository>().createInvite(d.id);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kode undangan dokter'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(code, style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: Gap.md),
            Text(
              'Berikan kode ini langsung kepada ${d.name}. Berlaku 7 hari dan sekali pakai. Dokter mendaftar akun '
              'mitra dengan email ${d.email ?? 'yang Anda isi'}, lalu memasukkan kode di menu "Saya dokter". '
              'Kode ini hanya ditampilkan sekarang.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: code)),
            child: const Text('Salin'),
          ),
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Tutup')),
        ],
      ),
    );
  });

  Future<void> _toggle(StaffDoctor d, bool active) => _run(() async {
    await context.read<ClinicRepository>().setDoctorActive(d.id, active);
    _reload();
  });

  @override
  Widget build(BuildContext context) {
    return PartnerScaffold(
      title: 'Dokter',
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add_doctor'),
        onPressed: () async {
          await context.push('/mitra/dokter/baru');
          if (mounted) _reload();
        },
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Tambah dokter'),
      ),
      body: FutureBuilder<List<StaffDoctor>>(
        future: _future,
        builder: (context, snap) => AsyncView<List<StaffDoctor>>(
          snapshot: snap,
          onRetry: _reload,
          isEmpty: (l) => l.isEmpty,
          emptyTitle: 'Belum ada dokter',
          emptyMessage: 'Tambahkan dokter. Admin memeriksa nama dan SIP sebelum dokter tampil untuk pasien.',
          builder: (context, list) => PartnerList(children: [for (final d in list) _card(context, d)]),
        ),
      ),
    );
  }

  Widget _card(BuildContext context, StaffDoctor d) {
    final t = Theme.of(context);
    final canInvite = d.status == DoctorStatus.pending || d.status == DoctorStatus.approved;
    return Card(
      margin: const EdgeInsets.only(bottom: Gap.md),
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(d.name, style: t.textTheme.titleMedium),
            Text('${d.specialty} · ${formatRupiah(d.fee)} · ${d.slotMinutes} menit'),
            const SizedBox(height: Gap.sm),
            if (_recheck.contains(d.id)) ...[
              const StatusLabel(label: 'Menunggu verifikasi ulang', icon: Icons.autorenew, tone: StatusTone.warn),
              const SizedBox(height: Gap.xs),
              const Text(
                'Nama atau SIP diubah. Dokter tidak tampil untuk pasien baru dan tidak dapat memanggil antrean '
                'sampai diverifikasi ulang.',
                key: Key('recheck_note'),
              ),
            ] else
              doctorStatusLabel(d.status),
            if (d.status == DoctorStatus.rejected && d.statusReason != null)
              ReasonCard(reason: d.statusReason!),
            const SizedBox(height: Gap.sm),
            Wrap(
              spacing: Gap.sm,
              children: [
                TextButton(
                  key: Key('edit_${d.id}'),
                  onPressed: () async {
                    await context.push('/mitra/dokter/${d.id}');
                    if (mounted) _reload();
                  },
                  child: const Text('Ubah'),
                ),
                TextButton(
                  key: Key('sessions_${d.id}'),
                  onPressed: () => context.push('/mitra/dokter/${d.id}/jadwal'),
                  child: const Text('Jadwal'),
                ),
                if (canInvite)
                  TextButton(
                    key: Key('invite_${d.id}'),
                    onPressed: _working ? null : () => _invite(d),
                    child: const Text('Kode undangan'),
                  ),
                if (canInvite)
                  TextButton(
                    key: Key('deactivate_${d.id}'),
                    onPressed: _working ? null : () => _toggle(d, false),
                    child: const Text('Nonaktifkan'),
                  ),
                if (d.status == DoctorStatus.inactive)
                  TextButton(
                    key: Key('activate_${d.id}'),
                    onPressed: _working ? null : () => _toggle(d, true),
                    child: const Text('Aktifkan'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
