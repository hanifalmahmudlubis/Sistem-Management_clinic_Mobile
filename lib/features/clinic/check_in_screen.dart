import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/ops_logic.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/clinic_repository.dart';
import 'ops_widgets.dart';
import 'partner_widgets.dart';
import 'scanner_view.dart';

/// Check-in dengan kode booking: pindai QR pasien atau ketik kodenya. Mengetik selalu tersedia,
/// termasuk bila izin kamera ditolak.
class CheckInScreen extends StatefulWidget {
  const CheckInScreen({super.key});

  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

class _CheckInScreenState extends State<CheckInScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _done;
  String? _doneCode; // kode yang baru berhasil: pindaian ulang kode yang masih terlihat diabaikan

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit(String raw, {bool scanned = false}) async {
    if (_busy) return; // pemindai dan tombol tidak boleh mengirim dua kali
    final code = normalizeCode(raw);
    if (scanned && code == _doneCode) return;
    if (code.isEmpty) {
      setState(() {
        _error = 'Isi kode booking dulu.';
        _done = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _done = null;
    });
    try {
      await context.read<ClinicRepository>().checkIn(code);
      if (!mounted) return;
      _code.clear();
      _doneCode = code;
      setState(() => _done = 'Check-in berhasil untuk kode $code. Pasien masuk antrean hari ini.');
    } catch (e) {
      if (!mounted) return;
      final err = toAppException(e);
      setState(() => _error = err.code == 'not_found' ? 'Kode booking $code tidak ditemukan di klinik ini.' : err.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scanner = context.read<ScannerBuilder>();
    return PartnerScaffold(
      title: 'Check-in pasien',
      body: ClinicData<void>(
        load: (repo, clinic) async {},
        builder: (context, _, clinic, reload) => PartnerList(
          children: [
            Text('Pindai QR dari aplikasi pasien', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: Gap.sm),
            SizedBox(
              key: const Key('scanner_area'),
              child: scanner(context, (raw) => _submit(raw, scanned: true)),
            ),
            const SizedBox(height: Gap.xl),
            Text('Atau ketik kode booking', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: Gap.sm),
            TextField(
              key: const Key('code'),
              controller: _code,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              onSubmitted: _submit,
              decoration: const InputDecoration(labelText: 'Kode booking', helperText: 'Huruf besar atau kecil, spasi diabaikan.'),
            ),
            const SizedBox(height: Gap.lg),
            PrimaryButton(key: const Key('submit'), label: 'Check-in', busy: _busy, onPressed: () => _submit(_code.text)),
            const SizedBox(height: Gap.lg),
            if (_error != null) Text(_error!, key: const Key('error'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
            if (_done != null) ...[
              Text(_done!, key: const Key('done')),
              const SizedBox(height: Gap.md),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: () => context.pop(),
                child: const Text('Kembali ke hari ini'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
