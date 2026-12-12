import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/patient_repository.dart';
import '../auth/auth_widgets.dart';

/// Kode pasien berlaku 10 menit (sama dengan server). Hitung mundur dihitung dari tenggat (waktu dibuat + 10 menit),
/// bukan dari jumlah ketukan timer, sehingga tetap benar setelah aplikasi sempat dibekukan.
const patientCodeDuration = Duration(minutes: 10);

/// Kode sekali pakai (QR + 8 karakter) agar petugas klinik menautkan kunjungan langsung ke akun ini.
class PatientCodeScreen extends StatefulWidget {
  final DateTime Function()? clock;
  const PatientCodeScreen({super.key, this.clock});

  @override
  State<PatientCodeScreen> createState() => _PatientCodeScreenState();
}

class _PatientCodeScreenState extends State<PatientCodeScreen> with SubmitMixin<PatientCodeScreen> {
  String? _code;
  DateTime? _expiresAt;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _generate() async {
    final repo = context.read<PatientRepository>();
    await submit(() async {
      final code = await repo.createPatientCode();
      if (!mounted) return;
      _timer?.cancel();
      setState(() {
        _code = code;
        _expiresAt = _now.add(patientCodeDuration);
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return t.cancel();
        setState(() {});
        if (_left <= 0) t.cancel();
      });
    });
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _code!));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Kode disalin.')));
  }

  DateTime get _now => (widget.clock ?? DateTime.now)();

  /// Sisa detik (dibulatkan ke atas), tidak negatif.
  int get _left {
    final e = _expiresAt;
    if (e == null) return 0;
    final ms = e.difference(_now).inMilliseconds;
    return ms <= 0 ? 0 : (ms + 999) ~/ 1000;
  }

  String get _clock => '${(_left ~/ 60).toString().padLeft(2, '0')}:${(_left % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final active = _code != null && _left > 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Kode pasien')),
      body: SafeArea(
        child: ContentWidth(
          child: ListView(
            padding: const EdgeInsets.all(Gap.lg),
            children: [
              Text(
                'Kode ini untuk berobat langsung di klinik tanpa janji. Tunjukkan ke petugas, dan kunjungan itu otomatis masuk riwayat akun Anda. '
                'Kode hanya bisa dipakai sekali dan berlaku 10 menit.',
                style: t.textTheme.bodyMedium,
              ),
              const SizedBox(height: Gap.xl),
              if (active) ...[
                Center(
                  child: Semantics(
                    label: 'Kode QR pasien',
                    child: Container(
                      color: Colors.white,
                      padding: const EdgeInsets.all(Gap.md),
                      child: QrImageView(data: _code!, size: 200, backgroundColor: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(height: Gap.lg),
                Center(child: SelectableText(_code!, key: const Key('code'), style: t.textTheme.headlineMedium?.copyWith(letterSpacing: 4))),
                const SizedBox(height: Gap.sm),
                Center(child: Text('Berlaku $_clock lagi', key: const Key('countdown'))),
                const SizedBox(height: Gap.lg),
                OutlinedButton.icon(key: const Key('copy'), onPressed: _copy, icon: const Icon(Icons.copy_outlined), label: const Text('Salin kode')),
                const SizedBox(height: Gap.sm),
              ] else if (_code != null) ...[
                const Text('Kode sudah kedaluwarsa. Buat kode baru bila masih dibutuhkan.', key: Key('expired')),
                const SizedBox(height: Gap.md),
              ],
              ErrorText(error),
              PrimaryButton(
                key: const Key('generate'),
                label: _code == null ? 'Buat kode' : 'Buat ulang kode',
                busy: busy,
                onPressed: _generate,
              ),
              if (active)
                const Padding(
                  padding: EdgeInsets.only(top: Gap.sm),
                  child: Text('Membuat ulang kode membuat kode lama tidak berlaku.'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
