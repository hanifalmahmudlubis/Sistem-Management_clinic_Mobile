import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/safe_next.dart';
import '../../core/theme.dart';
import '../../data/patient_repository.dart';
import '../../models/account.dart';
import '../../models/review.dart';
import '../../state/session.dart';
import '../auth/auth_widgets.dart';

/// Melaporkan klinik atau ulasan. Tamu dikirim ke layar masuk lalu kembali ke halaman ini; akun mitra
/// (klinik, dokter, admin) tidak melapor. Tepat satu dari [clinicId] dan [reviewId].
Future<void> startReport(BuildContext context, {String? clinicId, String? reviewId}) async {
  assert((clinicId == null) != (reviewId == null));
  final session = context.read<Session>();
  if (session.stage != SessionStage.ready) {
    final here = GoRouter.of(context).routeInformationProvider.value.uri.toString();
    context.go(signInLocation(here));
    return;
  }
  if (session.role != Role.user || session.viaPassword) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Laporan hanya bisa dikirim dari akun pasien.')));
    return;
  }
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => ReportSheet(clinicId: clinicId, reviewId: reviewId),
  );
  if (sent == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Laporan terkirim. Terima kasih.')));
  }
}

class ReportSheet extends StatefulWidget {
  final String? clinicId;
  final String? reviewId;
  const ReportSheet({super.key, this.clinicId, this.reviewId});

  @override
  State<ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<ReportSheet> with SubmitMixin<ReportSheet> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  String get _text => _reason.text.trim();
  bool get _valid => _text.length >= reportMinLength && _text.length <= reportMaxLength;

  Future<void> _send() => submit(() async {
    await context.read<PatientRepository>().report(clinicId: widget.clinicId, reviewId: widget.reviewId, reason: _text);
    if (mounted) Navigator.pop(context, true);
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final what = widget.reviewId != null ? 'ulasan' : 'klinik';
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg + MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Laporkan $what', style: t.textTheme.titleLarge),
            const SizedBox(height: Gap.sm),
            Text('Ceritakan masalahnya (5 sampai 500 karakter). Admin akan memeriksa. Nama Anda tidak ditampilkan kepada klinik.', style: t.textTheme.bodyMedium),
            const SizedBox(height: Gap.md),
            TextField(
              key: const Key('report-reason'),
              controller: _reason,
              maxLength: reportMaxLength,
              minLines: 3,
              maxLines: 5,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Alasan laporan', border: OutlineInputBorder()),
            ),
            ErrorText(error),
            const SizedBox(height: Gap.sm),
            FilledButton(
              key: const Key('report-send'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: _valid && !busy ? _send : null,
              child: busy
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : const Text('Kirim laporan'),
            ),
          ],
        ),
      ),
    );
  }
}
