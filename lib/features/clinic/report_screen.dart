import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/csv.dart';
import '../../core/format.dart';
import '../../core/report_range.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/clinic_repository.dart';
import '../../models/report.dart';
import 'partner_widgets.dart';

/// Lainnya > Laporan klinik: janji dan pendapatan lunas per dokter untuk rentang hari WIB, dengan ekspor CSV.
/// Klinik yang dibekukan tetap bisa membuka layar ini (riwayat baca-saja). Hanya angka agregat; tidak ada data pasien.
class ReportScreen extends StatefulWidget {
  final DateTime Function()? clock;
  const ReportScreen({super.key, this.clock});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  late DateTime _today;
  late DateTime _from;
  late DateTime _to;
  ReportPreset? _preset = ReportPreset.week;
  String? _rangeError;
  late Future<List<ReportRow>> _future;

  @override
  void initState() {
    super.initState();
    _today = wibDay((widget.clock ?? DateTime.now)());
    final r = presetRange(ReportPreset.week, _today);
    _from = r.from;
    _to = r.to;
    _future = _load();
  }

  Future<List<ReportRow>> _load() => context.read<ClinicRepository>().clinicReport(_from, _to);

  void _apply(DateTime from, DateTime to, ReportPreset? preset) {
    final problem = validateReportRange(from, to);
    if (problem != null) {
      setState(() => _rangeError = problem.message);
      return;
    }
    setState(() {
      _from = from;
      _to = to;
      _preset = preset;
      _rangeError = null;
      _future = _load();
    });
  }

  Future<void> _pick() async {
    DateTime local(DateTime d) => DateTime(d.year, d.month, d.day);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(_today.year - 5, 1, 1),
      lastDate: local(_today),
      initialDateRange: DateTimeRange(start: local(_from), end: local(_to)),
      helpText: 'Pilih rentang tanggal',
      saveText: 'Pakai',
    );
    if (picked == null || !mounted) return;
    // Hanya tahun/bulan/hari yang dipakai; zona waktu perangkat tidak menggeser hari.
    _apply(
      DateTime.utc(picked.start.year, picked.start.month, picked.start.day),
      DateTime.utc(picked.end.year, picked.end.month, picked.end.day),
      null,
    );
  }

  Future<void> _export(List<ReportRow> rows) async {
    final share = context.read<CsvSharer>().share;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await share(csvBytes(reportCsv(rows)), 'laporan_${isoDate(_from)}_${isoDate(_to)}.csv');
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Berkas tidak bisa dibagikan. Coba lagi.')));
    }
  }

  static const _presetLabels = {
    ReportPreset.today: 'Hari ini',
    ReportPreset.week: '7 hari',
    ReportPreset.thisMonth: 'Bulan ini',
    ReportPreset.lastMonth: 'Bulan lalu',
  };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return PartnerScaffold(
      title: 'Laporan klinik',
      body: PartnerList(
        children: [
          Wrap(
            spacing: Gap.sm,
            runSpacing: Gap.sm,
            children: [
              for (final p in ReportPreset.values)
                ChoiceChip(
                  key: Key('report-preset-${p.name}'),
                  label: Text(_presetLabels[p]!),
                  selected: _preset == p,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: (_) {
                    final r = presetRange(p, _today);
                    _apply(r.from, r.to, p);
                  },
                ),
            ],
          ),
          const SizedBox(height: Gap.sm),
          OutlinedButton.icon(
            key: const Key('report-pick'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: _pick,
            icon: const Icon(Icons.date_range_outlined),
            label: const Text('Pilih tanggal sendiri'),
          ),
          const SizedBox(height: Gap.md),
          Text(
            key: const Key('report-range'),
            _from == _to ? formatDay(_from) : '${formatDay(_from)} sampai ${formatDay(_to)}',
            style: t.textTheme.titleMedium,
          ),
          Text('Hari dihitung menurut WIB. Angka hanya jumlah, tanpa data pasien.', style: t.textTheme.bodySmall),
          if (_rangeError != null) ...[
            const SizedBox(height: Gap.sm),
            Text(_rangeError!, key: const Key('report-range-error'), style: TextStyle(color: t.colorScheme.error)),
          ],
          const SizedBox(height: Gap.md),
          FutureBuilder<List<ReportRow>>(
            future: _future,
            builder: (context, snap) => AsyncView<List<ReportRow>>(
              snapshot: snap,
              onRetry: () => setState(() {
                _future = _load();
              }),
              isEmpty: (rows) => rows.isEmpty,
              emptyTitle: 'Belum ada dokter',
              emptyMessage: 'Tambahkan dokter agar laporan bisa ditampilkan.',
              builder: (context, rows) => _ReportBody(rows: rows, onExport: () => _export(rows)),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportBody extends StatelessWidget {
  final List<ReportRow> rows;
  final Future<void> Function() onExport;
  const _ReportBody({required this.rows, required this.onExport});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final totals = reportTotals(rows);
    final quiet = totals.total == 0 && totals.paidTotal == 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          key: const Key('report-totals'),
          child: Padding(
            padding: const EdgeInsets.all(Gap.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Total semua dokter', style: t.textTheme.titleMedium),
                const SizedBox(height: Gap.sm),
                Text('Pendapatan lunas: ${formatRupiahAmount(totals.paidTotal)}', style: t.textTheme.titleMedium),
                Text('Janji: ${totals.total}'),
                Text('Selesai: ${totals.completed}'),
                Text('Dibatalkan: ${totals.cancelled}'),
                Text('Tidak hadir: ${totals.noShow}'),
                Text('Belum selesai: ${totals.pending}'),
              ],
            ),
          ),
        ),
        if (quiet)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Gap.md),
            child: Text('Belum ada janji atau pembayaran pada rentang ini.', key: const Key('report-empty'), style: t.textTheme.bodyMedium),
          ),
        const SizedBox(height: Gap.md),
        for (final r in rows)
          Card(
            key: Key('report-doctor-${r.doctorId}'),
            margin: const EdgeInsets.only(bottom: Gap.md),
            child: Padding(
              padding: const EdgeInsets.all(Gap.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.doctorName, style: t.textTheme.titleMedium),
                  Text('Pendapatan lunas: ${formatRupiahAmount(r.paidTotal)}'),
                  Text('Janji: ${r.total} · Selesai: ${r.completed}'),
                  Text('Dibatalkan: ${r.cancelled} · Tidak hadir: ${r.noShow}'),
                  Text('Belum selesai: ${r.pending}'),
                ],
              ),
            ),
          ),
        const SizedBox(height: Gap.sm),
        PrimaryButton(key: const Key('report-export'), label: 'Ekspor CSV', icon: Icons.file_download_outlined, onPressed: onExport),
        const SizedBox(height: Gap.sm),
        Text(
          'Belum selesai = janji yang masih terkonfirmasi, sudah check-in, atau sedang diperiksa. '
          'Berkas CSV berisi nama dokter dan angka saja. Pendapatan dihitung dari tagihan lunas menurut tanggal pembayaran; '
          'tagihan yang dibatalkan tidak dihitung.',
          style: t.textTheme.bodySmall,
        ),
      ],
    );
  }
}
