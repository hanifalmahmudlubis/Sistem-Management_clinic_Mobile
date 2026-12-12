import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/admin_repository.dart';
import '../../models/review.dart';
import '../auth/auth_widgets.dart';
import '../browse/review_widgets.dart';

/// Tab Laporan: laporan penyalahgunaan yang terbuka. Pelapor hanya tampil sebagai id pendek (bukan nama/telepon).
/// Tindakan: tolak, sembunyikan ulasan, atau bekukan klinik; semuanya tercatat di log.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late Future<List<AbuseReport>> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<AdminRepository>().openReports();
  }

  void _reload() {
    final next = context.read<AdminRepository>().openReports();
    setState(() {
      _future = next;
    });
  }

  Future<void> _act(AbuseReport r, String action, String title, {required bool needNote}) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => _ActionDialog(report: r, action: action, title: title, needNote: needNote),
    );
    if (done == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Laporan ditindaklanjuti.')));
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Laporan')),
    body: SafeArea(
      child: FutureBuilder<List<AbuseReport>>(
        future: _future,
        builder: (context, snap) => AsyncView<List<AbuseReport>>(
          snapshot: snap,
          onRetry: _reload,
          isEmpty: (l) => l.isEmpty,
          emptyTitle: 'Tidak ada laporan terbuka',
          emptyMessage: 'Laporan dari pengguna muncul di sini.',
          builder: (context, list) => RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ContentWidth(
              child: ListView.separated(
                padding: const EdgeInsets.all(Gap.lg),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: Gap.md),
                itemBuilder: (context, i) => _ReportCard(report: list[i], onAct: _act),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _ReportCard extends StatelessWidget {
  final AbuseReport report;
  final Future<void> Function(AbuseReport, String, String, {required bool needNote}) onAct;
  const _ReportCard({required this.report, required this.onAct});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final r = report;
    return Card(
      key: Key('report-${r.id}'),
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(r.isReview ? 'Ulasan dilaporkan' : 'Klinik dilaporkan: ${r.clinicName ?? '-'}', style: t.textTheme.titleMedium),
            if (r.isReview) ...[
              const SizedBox(height: Gap.xs),
              Wrap(
                spacing: Gap.md,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [if (r.reviewRating != null) StarsRow(r.reviewRating!), Text(r.reviewerName ?? '')],
              ),
              if (r.reviewBody != null) Text(r.reviewBody!),
            ],
            const SizedBox(height: Gap.sm),
            Text('Alasan: ${r.reason}'),
            Text('Pelapor: ${r.reporterRef} · ${formatWibDate(r.createdAt)}', style: t.textTheme.bodySmall),
            const SizedBox(height: Gap.md),
            Wrap(
              spacing: Gap.sm,
              runSpacing: Gap.sm,
              children: [
                OutlinedButton(
                  key: Key('dismiss-${r.id}'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => onAct(r, 'dismiss', 'Tolak laporan', needNote: false),
                  child: const Text('Tolak laporan'),
                ),
                if (r.isReview)
                  FilledButton(
                    key: Key('hide-${r.id}'),
                    style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                    onPressed: () => onAct(r, 'hide_review', 'Sembunyikan ulasan', needNote: true),
                    child: const Text('Sembunyikan ulasan'),
                  ),
                OutlinedButton(
                  key: Key('suspend-${r.id}'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => onAct(r, 'suspend_clinic', 'Bekukan klinik', needNote: true),
                  child: const Text('Bekukan klinik'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionDialog extends StatefulWidget {
  final AbuseReport report;
  final String action;
  final String title;
  final bool needNote;
  const _ActionDialog({required this.report, required this.action, required this.title, required this.needNote});

  @override
  State<_ActionDialog> createState() => _ActionDialogState();
}

class _ActionDialogState extends State<_ActionDialog> with SubmitMixin<_ActionDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  bool get _valid => !widget.needNote || _note.text.trim().length >= 5;

  Future<void> _run() => submit(() async {
    final text = _note.text.trim();
    await context.read<AdminRepository>().resolveReport(widget.report.id, widget.action, note: text.isEmpty ? null : text);
    if (mounted) Navigator.pop(context, true);
  });

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.needNote ? 'Alasan wajib (minimal 5 karakter). Tindakan ini tercatat di log.' : 'Catatan boleh dikosongkan. Tindakan ini tercatat di log.'),
          const SizedBox(height: Gap.md),
          TextField(
            key: const Key('action-note'),
            controller: _note,
            maxLength: reportMaxLength,
            minLines: 2,
            maxLines: 4,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: widget.needNote ? 'Alasan' : 'Catatan', border: const OutlineInputBorder()),
          ),
          ErrorText(error),
        ],
      ),
    ),
    actions: [
      TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: busy ? null : () => Navigator.pop(context, false), child: const Text('Batal')),
      FilledButton(
        key: const Key('action-confirm'),
        style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: _valid && !busy ? _run : null,
        child: Text(widget.title),
      ),
    ],
  );
}
