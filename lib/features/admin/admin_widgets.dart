import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/links.dart';
import '../../core/theme.dart';
import '../clinic/partner_widgets.dart';

/// Alasan keputusan admin: minimal 5 karakter setelah dirapikan (sama dengan aturan di UI semua keputusan).
const minReasonLength = 5;
bool validReason(String text) => tidy(text).length >= minReasonLength;

const reasonHelper = 'Wajib, minimal $minReasonLength karakter. Alasan terbaca oleh pemohon dan tercatat di log.';

/// Menjalankan [action]; galat ditampilkan sebagai pesan Indonesia. Mengembalikan true bila berhasil.
Future<bool> runAdminAction(BuildContext context, Future<void> Function() action, {String? success}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(toAppException(e).message)));
    return false;
  }
  if (success != null) messenger.showSnackBar(SnackBar(content: Text(success)));
  return true;
}

/// Kembali ke layar sebelumnya dengan hasil `true` (agar daftar memuat ulang), atau ke antrean bila dibuka langsung.
void finishReview(BuildContext context) {
  if (context.canPop()) {
    context.pop(true);
  } else {
    context.go('/admin/antrean');
  }
}

/// Kartu berjudul untuk satu kelompok data.
class AdminSection extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const AdminSection({super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: Gap.md),
    child: Padding(
      padding: const EdgeInsets.all(Gap.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: Gap.sm),
          ...children,
        ],
      ),
    ),
  );
}

/// Satu baris "label: nilai". Teks bebas dari pemohon ditampilkan apa adanya sebagai teks biasa.
class InfoRow extends StatelessWidget {
  final String label;
  final String? value;
  final Widget? trailing;
  const InfoRow(this.label, this.value, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Label dan nilai berbagi lebar secara fleksibel (tidak ada lebar tetap) agar muat pada teks besar.
          Flexible(
            flex: 2,
            child: Text(label, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
          ),
          const SizedBox(width: Gap.md),
          Expanded(flex: 3, child: Text(value == null || value!.isEmpty ? '-' : value!, style: t.textTheme.bodyLarge)),
          ?trailing,
        ],
      ),
    );
  }
}

/// Tombol ke situs resmi untuk mencocokkan izin, NIB, dan SIP. Dibuka lewat [UrlOpener] yang disuntik.
class ReviewLinks extends StatelessWidget {
  const ReviewLinks({super.key});

  Future<void> _open(BuildContext context, Uri uri) async {
    final open = context.read<UrlOpener>();
    final messenger = ScaffoldMessenger.of(context);
    var ok = false;
    try {
      ok = await open(uri);
    } catch (_) {
      ok = false;
    }
    if (!ok) messenger.showSnackBar(const SnackBar(content: Text('Tidak bisa membuka tautan di perangkat ini.')));
  }

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Gap.sm,
    runSpacing: Gap.sm,
    children: [
      OutlinedButton.icon(
        key: const Key('open_oss'),
        onPressed: () => _open(context, ossUri),
        icon: const Icon(Icons.open_in_new),
        label: const Text('Buka OSS (izin dan NIB)'),
      ),
      OutlinedButton.icon(
        key: const Key('open_sdmk'),
        onPressed: () => _open(context, healthWorkforceUri),
        icon: const Icon(Icons.open_in_new),
        label: const Text('Cek tenaga kesehatan (SIP)'),
      ),
    ],
  );
}

/// Kolom alasan dengan teks bantuan standar.
class ReasonField extends StatelessWidget {
  final Key fieldKey;
  final TextEditingController controller;
  final String label;
  const ReasonField({super.key, required this.fieldKey, required this.controller, this.label = 'Alasan'});

  @override
  Widget build(BuildContext context) => TextField(
    key: fieldKey,
    controller: controller,
    minLines: 2,
    maxLines: 4,
    maxLength: 500,
    decoration: InputDecoration(labelText: label, helperText: reasonHelper),
  );
}
