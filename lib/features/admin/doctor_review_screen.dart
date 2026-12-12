import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/admin_repository.dart';
import '../../models/admin.dart';
import '../../models/partner.dart';
import '../clinic/partner_widgets.dart';
import 'admin_widgets.dart';

/// Berkas satu dokter: SIP, email undangan, klinik, lalu setujui atau tolak (alasan wajib).
class DoctorReviewScreen extends StatefulWidget {
  final String id;
  /// Hanya untuk tes; bawaannya waktu perangkat.
  final DateTime Function()? clock;
  const DoctorReviewScreen({super.key, required this.id, this.clock});

  @override
  State<DoctorReviewScreen> createState() => _DoctorReviewScreenState();
}

class _DoctorReviewScreenState extends State<DoctorReviewScreen> {
  late Future<DoctorFile> _future;
  final _reason = TextEditingController();
  bool _working = false;
  // Penjaga di layar saja: database tidak memeriksanya (lihat docs/PRIVACY.md).
  bool _phoneConfirmed = false;

  @override
  void initState() {
    super.initState();
    _future = context.read<AdminRepository>().doctorFile(widget.id);
    _reason.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _reload() {
    final next = context.read<AdminRepository>().doctorFile(widget.id);
    setState(() {
      _future = next;
    });
  }

  Future<void> _decide({required bool approve}) async {
    if (_working) return;
    setState(() => _working = true);
    final repo = context.read<AdminRepository>();
    final ok = await runAdminAction(
      context,
      () => repo.decideDoctor(widget.id, approve: approve, reason: approve ? null : tidy(_reason.text)),
      success: approve ? 'Dokter disetujui.' : 'Dokter ditolak.',
    );
    if (!mounted) return;
    setState(() => _working = false);
    if (ok) finishReview(context);
  }

  @override
  Widget build(BuildContext context) => PartnerScaffold(
    title: 'Pemeriksaan dokter',
    body: FutureBuilder<DoctorFile>(
      future: _future,
      builder: (context, snap) => AsyncView<DoctorFile>(snapshot: snap, onRetry: _reload, builder: _body),
    ),
  );

  Widget _body(BuildContext context, DoctorFile f) {
    final d = f.doctor;
    final t = Theme.of(context);
    final now = (widget.clock ?? DateTime.now)();
    final expired = d.sipExpiresOn != null && daysUntilWib(d.sipExpiresOn!, now) < 0;
    return PartnerList(
      children: [
        Text(d.name, style: t.textTheme.headlineSmall),
        const SizedBox(height: Gap.sm),
        Align(alignment: Alignment.centerLeft, child: doctorStatusLabel(d.status)),
        if (d.statusReason != null) ReasonCard(title: 'Alasan terakhir', reason: d.statusReason!),
        const SizedBox(height: Gap.md),
        AdminSection(
          title: 'Data dokter',
          children: [
            InfoRow('Spesialisasi', d.specialty),
            InfoRow('Email undangan', d.email),
            InfoRow('SIP', d.sip),
            InfoRow(
              'SIP berlaku',
              d.sipExpiresOn == null ? null : '${formatWibDate(d.sipExpiresOn!)}${expired ? ' (sudah kedaluwarsa)' : ''}',
            ),
            if (d.bio != null && d.bio!.isNotEmpty) InfoRow('Profil', d.bio),
          ],
        ),
        AdminSection(
          title: 'Klinik',
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(f.clinicName),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/admin/klinik/${f.clinicId}'),
            ),
          ],
        ),
        AdminSection(
          title: 'Tautan pemeriksaan',
          children: const [
            Text('Cocokkan SIP dokter di data tenaga kesehatan resmi.'),
            SizedBox(height: Gap.md),
            ReviewLinks(),
          ],
        ),
        if (d.status == DoctorStatus.pending)
          AdminSection(
            title: 'Keputusan',
            children: [
              Text('Email yang akan disetujui: ${d.email ?? '-'}', style: t.textTheme.titleSmall),
              CheckboxListTile(
                key: const Key('confirm_doctor_email'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _phoneConfirmed,
                onChanged: _working ? null : (v) => setState(() => _phoneConfirmed = v ?? false),
                title: const Text('Saya sudah menelepon dokter dan mengonfirmasi email dokter'),
              ),
              PrimaryButton(
                key: const Key('approve_doctor'),
                label: 'Setujui',
                icon: Icons.verified_outlined,
                onPressed: _working || !_phoneConfirmed ? null : () => _decide(approve: true),
              ),
              const SizedBox(height: Gap.lg),
              ReasonField(fieldKey: const Key('reason'), controller: _reason, label: 'Alasan (wajib bila ditolak)'),
              const SizedBox(height: Gap.sm),
              PrimaryButton(
                key: const Key('reject_doctor'),
                label: 'Tolak',
                onPressed: _working || !validReason(_reason.text) ? null : () => _decide(approve: false),
              ),
            ],
          )
        else
          const AdminSection(title: 'Keputusan', children: [Text('Dokter ini sudah diputuskan atau sedang nonaktif.')]),
      ],
    );
  }
}
