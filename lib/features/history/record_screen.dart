import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/prescription_pdf.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/patient_repository.dart';
import '../../models/record.dart';
import '../auth/auth_widgets.dart';

/// Satu rekam medis milik pasien. Hanya pasien pemilik yang bisa membukanya.
class RecordScreen extends StatefulWidget {
  final String id;
  const RecordScreen({super.key, required this.id});

  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> {
  late Future<MedicalRecord> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<PatientRepository>().record(widget.id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Rekam medis')),
      body: SafeArea(
        child: FutureBuilder<MedicalRecord>(
          future: _future,
          builder: (context, snap) => AsyncView<MedicalRecord>(
            snapshot: snap,
            onRetry: () => setState(() {
              _future = context.read<PatientRepository>().record(widget.id);
            }),
            builder: (context, r) => ContentWidth(child: _Body(r: r)),
          ),
        ),
      ),
    );
  }
}

class _Body extends StatefulWidget {
  final MedicalRecord r;
  const _Body({required this.r});

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  String? _error;

  Future<void> _pdf() async {
    final share = context.read<PdfSharer>();
    setState(() => _error = null);
    try {
      final bytes = await buildPrescriptionPdf(widget.r);
      await share(bytes, 'resep-${isoDate(wibDay(widget.r.createdAt))}.pdf');
    } catch (e) {
      if (mounted) setState(() => _error = e is AppException ? e.message : 'Resep tidak bisa dibuat atau dibagikan. Coba lagi.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final t = Theme.of(context);
    Widget section(String title, String? body, {Key? key}) => body == null || body.trim().isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(bottom: Gap.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(title, style: t.textTheme.titleMedium), Text(body, key: key)],
            ),
          );
    return ListView(
      padding: const EdgeInsets.all(Gap.lg),
      children: [
        Text(r.clinicName, style: t.textTheme.headlineSmall),
        Text(r.doctorName, style: t.textTheme.bodyLarge),
        Text(formatWibDateLong(r.createdAt), style: t.textTheme.bodyMedium),
        const SizedBox(height: Gap.xl),
        section('Keluhan dan riwayat', r.subjective),
        section('Hasil pemeriksaan', r.objective),
        section('Diagnosis', r.assessment, key: const Key('assessment')),
        section('Rencana', r.plan),
        if (r.prescriptions.isNotEmpty) ...[
          Text('Resep', style: t.textTheme.titleMedium),
          const SizedBox(height: Gap.xs),
          for (final p in r.prescriptions)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.sm),
              child: Text([p.name, if (p.dose.isNotEmpty) p.dose, if (p.instructions.isNotEmpty) p.instructions].join(' - ')),
            ),
          const SizedBox(height: Gap.sm),
          OutlinedButton.icon(
            key: const Key('pdf'),
            onPressed: _pdf,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Unduh resep (PDF)'),
          ),
          const SizedBox(height: Gap.xs),
          Text('PDF resep tidak memuat diagnosis.', style: t.textTheme.bodySmall),
          const SizedBox(height: Gap.lg),
        ],
        ErrorText(_error),
        section('Catatan dokter untuk Anda', r.patientNote),
        if (r.addenda.isNotEmpty) ...[
          Text('Catatan tambahan', style: t.textTheme.titleMedium),
          for (final a in r.addenda)
            Padding(
              padding: const EdgeInsets.only(top: Gap.xs, bottom: Gap.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [Text(formatWibDate(a.createdAt), style: t.textTheme.bodySmall), Text(a.body)],
              ),
            ),
          const SizedBox(height: Gap.lg),
        ],
        OutlinedButton.icon(
          key: const Key('invoice'),
          onPressed: () => context.push('/tagihan/${r.appointmentId}'),
          icon: const Icon(Icons.receipt_long_outlined),
          label: const Text('Lihat tagihan'),
        ),
        const SizedBox(height: Gap.sm),
        OutlinedButton.icon(
          key: const Key('review-visit'),
          onPressed: () => context.push('/janji/${r.appointmentId}'),
          icon: const Icon(Icons.rate_review_outlined),
          label: const Text('Ulasan kunjungan'),
        ),
      ],
    );
  }
}
