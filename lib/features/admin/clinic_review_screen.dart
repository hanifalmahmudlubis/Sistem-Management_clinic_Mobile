import 'dart:async';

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

const _fieldLabels = {
  'name': 'Nama',
  'kind': 'Jenis',
  'address': 'Alamat',
  'district': 'Kecamatan',
  'phone': 'Telepon kantor',
  'lat': 'Lintang',
  'lng': 'Bujur',
  'license_no': 'Nomor izin',
  'license_expires_on': 'Izin berlaku sampai',
  'nib': 'NIB',
  'pj_name': 'Penanggung jawab',
  'pj_sip': 'SIP penanggung jawab',
  'pj_sip_expires_on': 'SIP berlaku sampai',
  'contact_name': 'Nama kontak',
  'contact_phone': 'HP kontak',
};

/// Nomor telepon yang diisi pemohon di formulir (kantor dan HP kontak); yang kosong dilewati.
List<String> formPhones(OwnClinic c) => [
  for (final p in [c.phone, c.license.contactPhone])
    if (p != null && p.trim().isNotEmpty) p,
];

/// Berkas satu klinik: data izin, tautan pemeriksaan, keputusan (setujui / perbaikan / tolak), usulan
/// perubahan, bekukan dan aktifkan kembali.
class ClinicReviewScreen extends StatefulWidget {
  final String id;
  /// Hanya untuk tes; bawaannya waktu perangkat.
  final DateTime Function()? clock;
  const ClinicReviewScreen({super.key, required this.id, this.clock});

  @override
  State<ClinicReviewScreen> createState() => _ClinicReviewScreenState();
}

class _ClinicReviewScreenState extends State<ClinicReviewScreen> {
  late Future<ClinicFile> _future;
  final _source = TextEditingController();
  final _reason = TextEditingController();
  final _changeReason = TextEditingController();
  bool _license = false, _nib = false, _sip = false, _phone = false;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _future = context.read<AdminRepository>().clinicFile(widget.id);
    for (final c in [_source, _reason, _changeReason]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _source.dispose();
    _reason.dispose();
    _changeReason.dispose();
    super.dispose();
  }

  AdminRepository get _repo => context.read<AdminRepository>();

  void _reload() {
    final next = _repo.clinicFile(widget.id);
    setState(() {
      _future = next;
    });
  }

  /// Menjalankan tulisan; berhasil -> kembali ke daftar. Satu tindakan pada satu waktu.
  Future<void> _decide(Future<void> Function() action, String success) async {
    if (_working) return;
    setState(() => _working = true);
    final ok = await runAdminAction(context, action, success: success);
    if (!mounted) return;
    setState(() => _working = false);
    if (ok) finishReview(context);
  }

  bool get _canApprove => _license && _nib && _sip && _phone && tidy(_source.text).length >= 8;

  Future<void> _approve(String id) => _decide(
    () => _repo.decideClinic(
      id,
      ClinicDecision.approved,
      checks: ClinicChecks(license: _license, nib: _nib, sip: _sip, phone: _phone, phoneSource: tidy(_source.text)),
    ),
    'Klinik disetujui.',
  );

  Future<void> _reject(String id, ClinicDecision d, String success) =>
      _decide(() => _repo.decideClinic(id, d, reason: tidy(_reason.text)), success);

  Future<void> _suspend(ClinicFile f) async {
    final reason = await showDialog<String>(context: context, builder: (_) => const _SuspendDialog());
    if (reason == null || !mounted) return;
    await _decide(() => _repo.suspend(f.clinic.id, reason), 'Klinik dibekukan.');
  }

  Future<void> _addNote(ClinicFile f) async {
    final note = await showDialog<String>(context: context, builder: (_) => const _NoteDialog());
    if (note == null || !mounted) return;
    if (_working) return;
    setState(() => _working = true);
    await runAdminAction(context, () => _repo.addNote('clinic', f.clinic.id, note), success: 'Catatan disimpan.');
    if (mounted) setState(() => _working = false);
  }

  @override
  Widget build(BuildContext context) {
    return PartnerScaffold(
      title: 'Pemeriksaan klinik',
      body: FutureBuilder<ClinicFile>(
        future: _future,
        builder: (context, snap) => AsyncView<ClinicFile>(snapshot: snap, onRetry: _reload, builder: _body),
      ),
    );
  }

  Widget _body(BuildContext context, ClinicFile f) {
    final c = f.clinic;
    final l = c.license;
    final t = Theme.of(context);
    final now = (widget.clock ?? DateTime.now)();
    return PartnerList(
      children: [
        Text(c.name ?? 'Klinik tanpa nama', style: t.textTheme.headlineSmall),
        const SizedBox(height: Gap.sm),
        Align(alignment: Alignment.centerLeft, child: clinicStatusLabel(c.status)),
        if (c.statusReason != null) ReasonCard(title: 'Alasan terakhir', reason: c.statusReason!),
        const SizedBox(height: Gap.md),
        AdminSection(
          title: 'Data klinik',
          children: [
            InfoRow('Jenis', c.kind),
            InfoRow('Alamat', c.address),
            InfoRow('Kecamatan', c.district),
            InfoRow('Telepon kantor', c.phone),
          ],
        ),
        AdminSection(
          title: 'Izin dan penanggung jawab',
          children: [
            InfoRow('Nomor izin', l.licenseNo),
            InfoRow('Izin berlaku', _dateWithWarning(c.licenseExpiresOn, now)),
            InfoRow('NIB', l.nib),
            InfoRow('Penanggung jawab', l.pjName),
            InfoRow('SIP', l.pjSip),
            InfoRow('SIP berlaku', _dateWithWarning(l.pjSipExpiresOn, now)),
          ],
        ),
        AdminSection(
          title: 'Kontak pemohon',
          children: [
            InfoRow('Nama', l.contactName),
            InfoRow('HP', l.contactPhone),
            if (f.check != null) InfoRow('Sumber nomor', f.check!.phoneSource),
          ],
        ),
        AdminSection(
          title: 'Tautan pemeriksaan',
          children: const [
            Text('Cocokkan izin dan NIB di OSS, serta SIP penanggung jawab di data tenaga kesehatan resmi.'),
            SizedBox(height: Gap.md),
            ReviewLinks(),
          ],
        ),
        if (f.pendingChange != null) _changeSection(context, f.pendingChange!),
        if (f.doctors.isNotEmpty)
          AdminSection(
            title: 'Dokter',
            children: [
              for (final d in f.doctors)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(d.name),
                  subtitle: Text(d.specialty),
                  trailing: doctorStatusLabel(d.status),
                  onTap: () async {
                    final changed = await context.push<bool>('/admin/dokter/${d.id}');
                    if (changed == true && mounted) _reload();
                  },
                ),
            ],
          ),
        ..._decision(context, f),
        const SizedBox(height: Gap.md),
        OutlinedButton.icon(
          key: const Key('add_note'),
          onPressed: _working ? null : () => _addNote(f),
          icon: const Icon(Icons.note_add_outlined),
          label: const Text('Tambah catatan admin'),
        ),
      ],
    );
  }

  String? _dateWithWarning(DateTime? d, DateTime now) {
    if (d == null) return null;
    final days = daysUntilWib(d, now);
    final base = formatWibDate(d);
    if (days < 0) return '$base (sudah kedaluwarsa)';
    if (days <= licenseWarningDays) return '$base ($days hari lagi)';
    return base;
  }

  Widget _changeSection(BuildContext context, ClinicChange ch) {
    return AdminSection(
      title: 'Usulan perubahan data',
      children: [
        const Text('Data lama tetap tampil untuk pasien sampai usulan ini disetujui.'),
        const SizedBox(height: Gap.sm),
        for (final e in ch.payload.entries) InfoRow(_fieldLabels[e.key] ?? e.key, '${e.value ?? '-'}'),
        const SizedBox(height: Gap.md),
        ReasonField(fieldKey: const Key('change_reason'), controller: _changeReason, label: 'Alasan (wajib bila ditolak)'),
        const SizedBox(height: Gap.sm),
        PrimaryButton(
          key: const Key('approve_change'),
          label: 'Setujui usulan',
          onPressed: _working ? null : () => _decide(() => _repo.decideChange(ch.id, approve: true), 'Usulan disetujui.'),
        ),
        const SizedBox(height: Gap.sm),
        PrimaryButton(
          key: const Key('reject_change'),
          label: 'Tolak usulan',
          onPressed: _working || !validReason(_changeReason.text)
              ? null
              : () => _decide(
                  () => _repo.decideChange(ch.id, approve: false, reason: tidy(_changeReason.text)),
                  'Usulan ditolak.',
                ),
        ),
      ],
    );
  }

  List<Widget> _decision(BuildContext context, ClinicFile f) {
    final c = f.clinic;
    final t = Theme.of(context);
    switch (c.status) {
      case ClinicStatus.submitted:
        return [
          AdminSection(
            title: 'Keputusan',
            children: [
              Text('Pemeriksaan wajib', style: t.textTheme.titleSmall),
              CheckboxListTile(
                key: const Key('check_license'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _license,
                onChanged: (v) => setState(() => _license = v ?? false),
                title: const Text('Nomor izin cocok'),
              ),
              CheckboxListTile(
                key: const Key('check_nib'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _nib,
                onChanged: (v) => setState(() => _nib = v ?? false),
                title: const Text('NIB cocok di OSS'),
              ),
              CheckboxListTile(
                key: const Key('check_sip'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _sip,
                onChanged: (v) => setState(() => _sip = v ?? false),
                title: const Text('SIP penanggung jawab cocok'),
              ),
              CheckboxListTile(
                key: const Key('check_phone'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _phone,
                onChanged: (v) => setState(() => _phone = v ?? false),
                title: const Text('Sudah menelepon klinik'),
              ),
              const SizedBox(height: Gap.sm),
              Text(
                'Telepon klinik hanya lewat nomor dari sumber selain formulir, misalnya daftar fasilitas '
                'kesehatan resmi, Google Maps, atau situs klinik sendiri.',
                style: t.textTheme.bodyMedium,
              ),
              const SizedBox(height: Gap.sm),
              if (formPhones(c).isNotEmpty)
                Text(
                  'Jangan pakai nomor ini (dari formulir): ${formPhones(c).join(', ')}',
                  style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.error),
                ),
              const SizedBox(height: Gap.md),
              TextField(
                key: const Key('phone_source'),
                controller: _source,
                decoration: const InputDecoration(
                  labelText: 'Sumber nomor telepon',
                  helperText: 'Dari mana nomor yang Anda telepon diperoleh (minimal 8 karakter). Jangan tulis nomor formulir.',
                  helperMaxLines: 3,
                ),
              ),
              const SizedBox(height: Gap.md),
              PrimaryButton(
                key: const Key('approve'),
                label: 'Setujui',
                icon: Icons.verified_outlined,
                onPressed: _working || !_canApprove ? null : () => _approve(c.id),
              ),
              const SizedBox(height: Gap.lg),
              ReasonField(fieldKey: const Key('reason'), controller: _reason),
              const SizedBox(height: Gap.sm),
              PrimaryButton(
                key: const Key('revise'),
                label: 'Minta perbaikan',
                onPressed: _working || !validReason(_reason.text)
                    ? null
                    : () => _reject(c.id, ClinicDecision.needsRevision, 'Permintaan perbaikan terkirim.'),
              ),
              const SizedBox(height: Gap.sm),
              PrimaryButton(
                key: const Key('reject'),
                label: 'Tolak',
                onPressed: _working || !validReason(_reason.text)
                    ? null
                    : () => _reject(c.id, ClinicDecision.rejected, 'Klinik ditolak.'),
              ),
            ],
          ),
        ];
      case ClinicStatus.approved:
        return [
          AdminSection(
            title: 'Tindakan',
            children: [
              PrimaryButton(
                key: const Key('suspend'),
                label: 'Bekukan klinik',
                icon: Icons.pause_circle_outline,
                // Tidak menunggu dialog: tombol tidak boleh berputar selama dialog terbuka.
                onPressed: _working ? null : () async => unawaited(_suspend(f)),
              ),
            ],
          ),
        ];
      case ClinicStatus.suspended:
        return [
          AdminSection(
            title: 'Tindakan',
            children: [
              ReasonField(fieldKey: const Key('reason'), controller: _reason, label: 'Alasan mengaktifkan kembali'),
              const SizedBox(height: Gap.sm),
              PrimaryButton(
                key: const Key('reactivate'),
                label: 'Aktifkan kembali',
                onPressed: _working || !validReason(_reason.text)
                    ? null
                    : () => _decide(() => _repo.reactivate(c.id, tidy(_reason.text)), 'Klinik aktif kembali.'),
              ),
            ],
          ),
        ];
      case ClinicStatus.needsRevision || ClinicStatus.rejected || ClinicStatus.draft:
        return [
          const AdminSection(
            title: 'Keputusan',
            children: [Text('Menunggu pemohon. Tidak ada tindakan admin pada status ini.')],
          ),
        ];
    }
  }
}

/// Bekukan: alasan wajib + konfirmasi dampak. Menutup dengan alasan (dirapikan) atau null bila dibatalkan.
class _SuspendDialog extends StatefulWidget {
  const _SuspendDialog();

  @override
  State<_SuspendDialog> createState() => _SuspendDialogState();
}

class _SuspendDialogState extends State<_SuspendDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Bekukan klinik?'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Klinik akan disembunyikan dari pasien dan semua janji mendatang di klinik ini akan dibatalkan.',
          ),
          const SizedBox(height: Gap.md),
          TextField(
            key: const Key('suspend_reason'),
            controller: _reason,
            minLines: 2,
            maxLines: 4,
            maxLength: 500,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Alasan', helperText: reasonHelper, helperMaxLines: 3),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
      FilledButton(
        key: const Key('confirm_suspend'),
        onPressed: validReason(_reason.text) ? () => Navigator.pop(context, tidy(_reason.text)) : null,
        child: const Text('Bekukan'),
      ),
    ],
  );
}

class _NoteDialog extends StatefulWidget {
  const _NoteDialog();

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Catatan admin'),
    content: TextField(
      key: const Key('note_text'),
      controller: _note,
      minLines: 2,
      maxLines: 5,
      maxLength: 1000,
      onChanged: (_) => setState(() {}),
      decoration: const InputDecoration(
        labelText: 'Catatan',
        helperText: 'Tercatat di log tindakan, mis. hasil menelepon klinik.',
        helperMaxLines: 2,
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
      FilledButton(
        key: const Key('save_note'),
        onPressed: validReason(_note.text) ? () => Navigator.pop(context, tidy(_note.text)) : null,
        child: const Text('Simpan'),
      ),
    ],
  );
}
