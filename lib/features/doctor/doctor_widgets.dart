import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Keadaan dokter yang belum aktif: dokter belum disetujui/menunggu verifikasi ulang, atau kliniknya tidak aktif.
/// Tidak ada data pasien di sini; arsip rekam medis sendiri tetap bisa dibuka.
class InactiveDoctorView extends StatelessWidget {
  const InactiveDoctorView({super.key});

  @override
  Widget build(BuildContext context) => Column(
    key: const Key('doctor_inactive'),
    children: [
      const MessageView(
        icon: Icons.lock_clock_outlined,
        title: 'Akun dokter belum aktif',
        message:
            'Akun Anda menunggu verifikasi ulang atau klinik Anda belum aktif. Antrean dan data pasien tidak '
            'ditampilkan sampai akun aktif kembali. Rekam medis yang pernah Anda tulis tetap bisa dibuka di Arsip.',
      ),
      OutlinedButton.icon(
        key: const Key('open_archive_inactive'),
        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: () => context.go('/dokter/arsip'),
        icon: const Icon(Icons.folder_open_outlined),
        label: const Text('Buka arsip'),
      ),
    ],
  );
}

/// Membatasi jumlah karakter (kode Unicode, sama dengan penghitungan server) tanpa memotong di tengah.
class RuneLimit extends TextInputFormatter {
  final int max;
  const RuneLimit(this.max);

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final runes = newValue.text.runes;
    if (runes.length <= max) return newValue;
    final text = String.fromCharCodes(runes.take(max));
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

int runeCount(String s) => s.runes.length;

/// Kolom isian medis: batas karakter, sisa karakter terlihat, dan tanpa saran/pembelajaran papan ketik.
class LimitedField extends StatelessWidget {
  final String name;
  final TextEditingController controller;
  final String label;
  final String? helper;
  final int max;
  final int minLines;
  final int maxLines;
  final String? errorText;
  final ValueChanged<String> onChanged;
  const LimitedField({
    super.key,
    required this.name,
    required this.controller,
    required this.label,
    required this.max,
    required this.onChanged,
    this.helper,
    this.minLines = 2,
    this.maxLines = 8,
    this.errorText,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Gap.lg),
    child: TextField(
      key: Key(name),
      controller: controller,
      minLines: minLines,
      maxLines: maxLines,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: false,
      inputFormatters: [RuneLimit(max)],
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        helperMaxLines: 3,
        errorText: errorText,
        errorMaxLines: 3,
        alignLabelWithHint: true,
        counter: Text('Sisa ${max - runeCount(controller.text)} karakter', key: Key('${name}_left')),
      ),
    ),
  );
}
