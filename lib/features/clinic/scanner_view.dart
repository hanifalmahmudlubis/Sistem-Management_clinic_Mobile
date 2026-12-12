import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/theme.dart';

/// Pembuat pemindai QR. Disuntik lewat Provider agar tes tidak memerlukan kamera.
typedef ScannerBuilder = Widget Function(BuildContext context, ValueChanged<String> onCode);

Widget defaultScannerBuilder(BuildContext context, ValueChanged<String> onCode) => ScannerView(onCode: onCode);

/// Pesan untuk galat kamera. Mengetik kode selalu tetap bisa dipakai.
String scannerErrorMessage(MobileScannerErrorCode code) => switch (code) {
  MobileScannerErrorCode.permissionDenied =>
    'Izin kamera ditolak. Ketik kode booking di bawah, atau izinkan kamera lewat pengaturan perangkat.',
  MobileScannerErrorCode.unsupported => 'Perangkat ini tidak punya kamera yang bisa dipakai. Ketik kode booking di bawah.',
  _ => 'Kamera tidak bisa dibuka. Ketik kode booking di bawah.',
};

/// Kotak pesan pengganti pemindai (kamera ditolak atau tidak ada).
class ScannerProblem extends StatelessWidget {
  final String message;
  const ScannerProblem({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(Gap.lg),
      decoration: BoxDecoration(color: t.colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Icon(Icons.no_photography_outlined, color: t.colorScheme.onSurfaceVariant),
          const SizedBox(width: Gap.md),
          Expanded(child: Text(message, key: const Key('scanner_problem'))),
        ],
      ),
    );
  }
}

/// Pemindai QR dari kamera. Kode yang sama tidak diteruskan berulang selama masih terlihat.
class ScannerView extends StatefulWidget {
  final ValueChanged<String> onCode;
  const ScannerView({super.key, required this.onCode});

  @override
  State<ScannerView> createState() => _ScannerViewState();
}

class _ScannerViewState extends State<ScannerView> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  String? _last;
  Timer? _forget;

  @override
  void dispose() {
    _forget?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    final raw = capture.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
    if (raw == null || raw == _last) return;
    _last = raw;
    // Kode yang sama boleh dipindai lagi setelah beberapa detik (mis. pindai ulang sesudah gagal).
    _forget?.cancel();
    _forget = Timer(const Duration(seconds: 3), () => _last = null);
    widget.onCode(raw);
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: 1,
        child: MobileScanner(
          controller: _controller,
          onDetect: _onDetect,
          errorBuilder: (context, error) => Center(child: ScannerProblem(message: scannerErrorMessage(error.errorCode))),
        ),
      ),
    );
  }
}
