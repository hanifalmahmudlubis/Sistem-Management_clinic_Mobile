import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../../models/partner.dart';

/// Kerangka layar mitra: judul, isi digulir, lebar dibatasi.
class PartnerScaffold extends StatelessWidget {
  final String title;
  final Widget body;
  final Widget? floatingActionButton;
  const PartnerScaffold({super.key, required this.title, required this.body, this.floatingActionButton});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    floatingActionButton: floatingActionButton,
    body: SafeArea(child: body),
  );
}

/// Daftar isi standar layar mitra.
class PartnerList extends StatelessWidget {
  final List<Widget> children;
  const PartnerList({super.key, required this.children});

  @override
  Widget build(BuildContext context) => ContentWidth(
    child: ListView(padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.lg, Gap.lg, 96), children: children),
  );
}

StatusLabel clinicStatusLabel(ClinicStatus s) => switch (s) {
  ClinicStatus.draft => const StatusLabel(label: 'Draf', icon: Icons.edit_note),
  ClinicStatus.submitted => const StatusLabel(label: 'Menunggu pemeriksaan admin', icon: Icons.hourglass_top),
  ClinicStatus.needsRevision => const StatusLabel(
    label: 'Perlu perbaikan',
    icon: Icons.report_outlined,
    tone: StatusTone.warn,
  ),
  ClinicStatus.approved => const StatusLabel(label: 'Terverifikasi', icon: Icons.verified, tone: StatusTone.good),
  ClinicStatus.rejected => const StatusLabel(label: 'Ditolak', icon: Icons.block, tone: StatusTone.warn),
  ClinicStatus.suspended => const StatusLabel(label: 'Dibekukan', icon: Icons.pause_circle_outline, tone: StatusTone.warn),
};

StatusLabel doctorStatusLabel(DoctorStatus s) => switch (s) {
  DoctorStatus.pending => const StatusLabel(label: 'Menunggu pemeriksaan admin', icon: Icons.hourglass_top),
  DoctorStatus.approved => const StatusLabel(label: 'Tampil untuk pasien', icon: Icons.verified, tone: StatusTone.good),
  DoctorStatus.rejected => const StatusLabel(label: 'Ditolak', icon: Icons.block, tone: StatusTone.warn),
  DoctorStatus.inactive => const StatusLabel(label: 'Nonaktif', icon: Icons.pause_circle_outline),
};

/// Kotak alasan dari admin. Teksnya isian manusia, jadi ditampilkan apa adanya sebagai teks biasa.
class ReasonCard extends StatelessWidget {
  final String title;
  final String reason;
  const ReasonCard({super.key, this.title = 'Alasan dari admin', required this.reason});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: Gap.md),
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: t.textTheme.titleSmall),
            const SizedBox(height: Gap.xs),
            Text(reason, style: t.textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}

/// Kolom tanggal `HH-BB-TTTT` dengan tombol kalender.
class DateField extends StatelessWidget {
  final String fieldKey;
  final TextEditingController controller;
  final String label;
  const DateField({super.key, required this.fieldKey, required this.controller, required this.label});

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: parseDate(controller.text) ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) controller.text = formatDateField(picked);
  }

  @override
  Widget build(BuildContext context) => TextFormField(
    key: Key(fieldKey),
    controller: controller,
    keyboardType: TextInputType.datetime,
    decoration: InputDecoration(
      labelText: label,
      hintText: 'HH-BB-TTTT',
      suffixIcon: IconButton(
        tooltip: 'Pilih tanggal',
        icon: const Icon(Icons.calendar_month_outlined),
        onPressed: () => _pick(context),
      ),
    ),
    validator: V.date,
  );
}

/// `31-12-2027` -> `2027-12-31`.
String? fieldToDb(String text) {
  final d = parseDate(text);
  return d == null ? null : dbDate(d);
}

String dbToField(DateTime? d) => d == null ? '' : formatDateField(d);

/// Spasi dirapikan seperti di database.
String tidy(String v) => v.trim().replaceAll(RegExp(r'\s+'), ' ');

const gapField = SizedBox(height: Gap.lg);
