import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/prescription_pdf.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/doctor_repository.dart';
import '../../models/doctor_work.dart';
import '../../models/record.dart';
import '../auth/auth_widgets.dart';
import '../clinic/partner_widgets.dart';
import 'doctor_widgets.dart';

/// Arsip rekam medis yang saya tulis: cari nama pasien dan tanggal. Selalu terbuka, juga untuk dokter nonaktif.
class DoctorArchiveScreen extends StatefulWidget {
  final DateTime Function()? clock;
  const DoctorArchiveScreen({super.key, this.clock});

  @override
  State<DoctorArchiveScreen> createState() => _DoctorArchiveScreenState();
}

class _DoctorArchiveScreenState extends State<DoctorArchiveScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  DateTime? _day;
  late Future<List<MedicalRecord>> _future;

  DateTime get _now => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<List<MedicalRecord>> _load() => context.read<DoctorRepository>().myRecords(query: _search.text, day: _day);

  void _reload() => setState(() {
    _future = _load();
  });

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _reload();
    });
  }

  Future<void> _pickDate() async {
    final today = wibDay(_now);
    final picked = await showDatePicker(
      context: context,
      initialDate: _day ?? today,
      firstDate: DateTime(2020),
      lastDate: today,
    );
    if (picked == null || !mounted) return;
    _day = DateTime.utc(picked.year, picked.month, picked.day);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Arsip')),
      body: SafeArea(
        child: PartnerList(
          children: [
            TextField(
              key: const Key('archive_search'),
              controller: _search,
              onChanged: _onSearch,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(labelText: 'Cari nama pasien', prefixIcon: Icon(Icons.search)),
            ),
            const SizedBox(height: Gap.md),
            Wrap(
              spacing: Gap.sm,
              runSpacing: Gap.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  key: const Key('archive_date'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text(_day == null ? 'Pilih tanggal' : formatDay(_day!)),
                ),
                if (_day != null)
                  TextButton.icon(
                    key: const Key('archive_date_clear'),
                    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                    onPressed: () {
                      _day = null;
                      _reload();
                    },
                    icon: const Icon(Icons.close),
                    label: const Text('Semua tanggal'),
                  ),
              ],
            ),
            const SizedBox(height: Gap.lg),
            FutureBuilder<List<MedicalRecord>>(
              future: _future,
              builder: (context, snap) => AsyncView<List<MedicalRecord>>(
                snapshot: snap,
                onRetry: _reload,
                isEmpty: (l) => l.isEmpty,
                emptyTitle: 'Tidak ada rekam medis',
                emptyMessage: 'Rekam medis yang Anda kirim akan tampil di sini.',
                builder: (context, list) => Column(children: [for (final r in list) _tile(context, r)]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, MedicalRecord r) => Card(
    key: Key('record_${r.id}'),
    margin: const EdgeInsets.only(bottom: Gap.sm),
    child: ListTile(
      minVerticalPadding: Gap.md,
      title: Text(r.patientName),
      subtitle: Text('${formatWibDate(r.createdAt)}\n${r.assessment}', maxLines: 3, overflow: TextOverflow.ellipsis),
      isThreeLine: true,
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push('/dokter/arsip/${r.id}'),
    ),
  );
}

class _DetailData {
  final MedicalRecord record;
  final DoctorProfile profile;
  const _DetailData(this.record, this.profile);
}

/// Satu rekam medis saya. Isi tidak pernah bisa diubah; satu-satunya penambahan adalah catatan tambahan.
class DoctorRecordScreen extends StatefulWidget {
  final String id;
  const DoctorRecordScreen({super.key, required this.id});

  @override
  State<DoctorRecordScreen> createState() => _DoctorRecordScreenState();
}

class _DoctorRecordScreenState extends State<DoctorRecordScreen> {
  late Future<_DetailData> _future;
  String? _error;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_DetailData> _load() async {
    final repo = context.read<DoctorRepository>();
    final r = await repo.record(widget.id);
    return _DetailData(r, await repo.me());
  }

  void _reload() => setState(() {
    _future = _load();
  });

  Future<void> _pdf(MedicalRecord r) async {
    final share = context.read<PdfSharer>();
    setState(() => _error = null);
    try {
      await share(await buildPrescriptionPdf(r), 'resep-${isoDate(wibDay(r.createdAt))}.pdf');
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is AppException ? e.message : 'Resep tidak bisa dibuat atau dibagikan. Coba lagi.';
        });
      }
    }
  }

  Future<void> _addAddendum(MedicalRecord r) async {
    final added = await showDialog<bool>(
      context: context,
      builder: (_) => _AddendumDialog(recordId: r.id),
    );
    if (added == true && mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Rekam medis saya')),
      body: SafeArea(
        child: FutureBuilder<_DetailData>(
          future: _future,
          builder: (context, snap) => AsyncView<_DetailData>(
            snapshot: snap,
            onRetry: _reload,
            builder: (context, d) => ContentWidth(child: _body(context, d)),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, _DetailData d) {
    final r = d.record;
    final t = Theme.of(context);
    Widget section(String title, String? body) => body == null || body.trim().isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(bottom: Gap.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.textTheme.titleMedium),
                Text(body),
              ],
            ),
          );
    return ListView(
      padding: const EdgeInsets.all(Gap.lg),
      children: [
        Text(r.patientName, style: t.textTheme.headlineSmall),
        Text('${r.clinicName} · ${formatWibDateLong(r.createdAt)}'),
        const SizedBox(height: Gap.xl),
        section('Keluhan dan riwayat', r.subjective),
        section('Hasil pemeriksaan', r.objective),
        section('Diagnosis', r.assessment),
        section('Rencana', r.plan),
        if (r.prescriptions.isNotEmpty) ...[
          Text('Resep', style: t.textTheme.titleMedium),
          const SizedBox(height: Gap.xs),
          for (final p in r.prescriptions)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.sm),
              child: Text(
                [p.name, if (p.dose.isNotEmpty) p.dose, if (p.instructions.isNotEmpty) p.instructions].join(' - '),
              ),
            ),
          const SizedBox(height: Gap.sm),
          OutlinedButton.icon(
            key: const Key('record_pdf'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => _pdf(r),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Cetak atau bagikan resep'),
          ),
          const SizedBox(height: Gap.xs),
          Text('PDF resep tidak memuat diagnosis.', style: t.textTheme.bodySmall),
          const SizedBox(height: Gap.lg),
        ],
        ErrorText(_error),
        section('Catatan untuk pasien', r.patientNote),
        Text('Catatan tambahan', style: t.textTheme.titleMedium),
        if (r.addenda.isEmpty) const Text('Belum ada catatan tambahan.'),
        for (final a in r.addenda)
          Padding(
            padding: const EdgeInsets.only(top: Gap.xs, bottom: Gap.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(formatWibDate(a.createdAt), style: t.textTheme.bodySmall),
                Text(a.body),
              ],
            ),
          ),
        const SizedBox(height: Gap.md),
        Text('Isi rekam medis dikunci. Koreksi dilakukan dengan menambah catatan.', style: t.textTheme.bodySmall),
        const SizedBox(height: Gap.sm),
        if (d.profile.isActive)
          OutlinedButton.icon(
            key: const Key('add_addendum'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => _addAddendum(r),
            icon: const Icon(Icons.note_add_outlined),
            label: const Text('Tambah catatan'),
          )
        else
          const Text(
            'Akun dokter belum aktif, jadi catatan tambahan belum bisa ditulis. Anda tetap bisa membaca rekam medis ini.',
            key: Key('addendum_blocked'),
          ),
      ],
    );
  }
}

class _AddendumDialog extends StatefulWidget {
  final String recordId;
  const _AddendumDialog({required this.recordId});

  @override
  State<_AddendumDialog> createState() => _AddendumDialogState();
}

class _AddendumDialogState extends State<_AddendumDialog> {
  final _body = TextEditingController();
  String? _fieldError;
  String? _error;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_body.text.trim().isEmpty) {
      setState(() => _fieldError = 'Catatan tidak boleh kosong.');
      return;
    }
    setState(() {
      _fieldError = null;
      _error = null;
    });
    try {
      await context.read<DoctorRepository>().addAddendum(widget.recordId, _body.text);
    } catch (e) {
      if (mounted) setState(() => _error = toAppException(e).message);
      return;
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Tambah catatan'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Catatan ditambahkan di bawah rekam medis dan tidak bisa diubah atau dihapus.'),
        const SizedBox(height: Gap.md),
        TextField(
          key: const Key('addendum_field'),
          controller: _body,
          minLines: 3,
          maxLines: 8,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: const [RuneLimit(recordTextMax)],
          onChanged: (_) => setState(() => _fieldError = null),
          decoration: InputDecoration(
            labelText: 'Catatan',
            errorText: _fieldError,
            counter: Text('Sisa ${recordTextMax - runeCount(_body.text)} karakter'),
          ),
        ),
        const SizedBox(height: Gap.md),
        ErrorText(_error),
        PrimaryButton(key: const Key('addendum_send'), label: 'Simpan catatan', onPressed: _send),
      ],
    ),
    actions: [
      TextButton(
        key: const Key('addendum_cancel'),
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text('Batal'),
      ),
    ],
  );
}
