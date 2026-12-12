import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/admin_repository.dart';
import '../../models/admin.dart';

/// Setiap `action` yang ditulis `private.log` di migrasi dan skrip harus punya label (dijaga tes).
const auditActionLabels = {
  'clinic_submitted': 'Klinik diajukan',
  'clinic_approved': 'Klinik disetujui',
  'clinic_needs_revision': 'Klinik diminta memperbaiki',
  'clinic_rejected': 'Klinik ditolak',
  'clinic_suspended': 'Klinik dibekukan',
  'clinic_reactivated': 'Klinik diaktifkan kembali',
  'clinic_change_approved': 'Usulan perubahan disetujui',
  'clinic_change_rejected': 'Usulan perubahan ditolak',
  'doctor_approved': 'Dokter disetujui',
  'doctor_rejected': 'Dokter ditolak',
  'doctor_linked': 'Dokter terhubung ke akun',
  'admin_note': 'Catatan admin',
  'admin_promoted': 'Akun dijadikan admin',
  'invoice_voided': 'Tagihan dibatalkan',
  'review_hidden': 'Ulasan disembunyikan',
  'report_dismissed': 'Laporan ditolak',
  'report_review_hidden': 'Laporan: ulasan disembunyikan',
  'report_closed': 'Laporan ditutup (target sudah ditindak)',
  'directory_hidden': 'Entri direktori disembunyikan',
  'account_deleted': 'Akun pasien dihapus',
};

const _targetLabels = {
  'clinic': 'klinik',
  'doctor': 'dokter',
  'clinic_change': 'usulan perubahan',
  'user': 'akun',
  'invoice': 'tagihan',
  'review': 'ulasan',
  'report': 'laporan',
  'directory': 'direktori',
  'account': 'akun pasien',
};

/// "Oleh 8 karakter id" (kosong = dijalankan sistem/skrip) dan jenis target, plus nama klinik bila ada.
String _whoWhat(AuditEntry e) {
  final who = e.actorId == null ? 'sistem' : e.actorId!.substring(0, e.actorId!.length < 8 ? e.actorId!.length : 8);
  final kind = _targetLabels[e.target] ?? e.target;
  final what = [?kind, ?e.clinicName].join(' ');
  return what.isEmpty ? 'Oleh $who' : 'Oleh $who · $what';
}

/// Tab Log: riwayat tindakan, hanya baca, dimuat per halaman.
class AuditLogScreen extends StatefulWidget {
  const AuditLogScreen({super.key});

  @override
  State<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<AuditLogScreen> {
  final _entries = <AuditEntry>[];
  bool _loading = true;
  bool _more = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _loadMore();
  }

  Future<void> _loadMore() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await context.read<AdminRepository>().auditLog(offset: _entries.length);
      if (!mounted) return;
      setState(() {
        _entries.addAll(page);
        _more = page.length >= auditPageSize;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    Widget body;
    if (_entries.isEmpty && _loading) {
      body = const Center(child: CircularProgressIndicator(semanticsLabel: 'Memuat'));
    } else if (_entries.isEmpty && _error != null) {
      body = MessageView(
        icon: Icons.cloud_off_outlined,
        title: 'Gagal memuat',
        message: toAppException(_error!).message,
        actionLabel: 'Coba lagi',
        onAction: _loadMore,
      );
    } else if (_entries.isEmpty) {
      body = const MessageView(icon: Icons.history, title: 'Belum ada catatan');
    } else {
      body = ContentWidth(
        child: ListView(
          padding: const EdgeInsets.all(Gap.lg),
          children: [
            for (final e in _entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Gap.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(auditActionLabels[e.action] ?? e.action, style: t.textTheme.titleSmall),
                    Text('${formatWibDate(e.createdAt)} ${formatWibTime(e.createdAt)} WIB', style: t.textTheme.bodySmall),
                    Text(_whoWhat(e), style: t.textTheme.bodySmall),
                    // Alasan adalah isian manusia: tampil apa adanya sebagai teks biasa.
                    if (e.reason != null) Text(e.reason!),
                  ],
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: Gap.md),
                child: Text(toAppException(_error!).message, style: TextStyle(color: t.colorScheme.error)),
              ),
            if (_more)
              Padding(
                padding: const EdgeInsets.only(top: Gap.md),
                child: OutlinedButton(
                  key: const Key('load_more'),
                  onPressed: _loading ? null : _loadMore,
                  child: Text(_loading ? 'Memuat...' : 'Muat lagi'),
                ),
              ),
          ],
        ),
      );
    }
    return Scaffold(appBar: AppBar(title: const Text('Log tindakan')), body: SafeArea(child: body));
  }
}
