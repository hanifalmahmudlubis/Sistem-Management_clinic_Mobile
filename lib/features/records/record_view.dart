import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../models/models.dart';

/// Tampilan rekam medis format SOAP (read-only).
class RecordView extends StatelessWidget {
  const RecordView(this.r, {super.key});
  final MedicalRecord r;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    Widget section(String title, String body) => body.trim().isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.textTheme.labelLarge?.copyWith(color: t.colorScheme.primary)),
                const SizedBox(height: 2),
                Text(body, style: t.textTheme.bodyMedium),
              ],
            ),
          );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.description_outlined, color: t.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(r.assessment, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text('${dateTime(r.date)} · ${r.doctorName}', style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
            section('S — Keluhan (Subjective)', r.subjective),
            section('O — Pemeriksaan (Objective)', r.objective),
            section('A — Diagnosis (Assessment)', r.assessment),
            section('P — Rencana (Plan)', r.plan),
            section('Resep', r.prescriptions.map((p) => '• $p').join('\n')),
            section('Catatan', r.notes),
          ],
        ),
      ),
    );
  }
}
