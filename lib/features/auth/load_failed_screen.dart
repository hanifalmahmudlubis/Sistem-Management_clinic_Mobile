import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/session.dart';
import '../../core/widgets.dart';
import 'auth_widgets.dart';

/// Ditampilkan bila akun tersimpan gagal dimuat (mis. tanpa koneksi).
class LoadFailedScreen extends StatefulWidget {
  const LoadFailedScreen({super.key});

  @override
  State<LoadFailedScreen> createState() => _LoadFailedScreenState();
}

class _LoadFailedScreenState extends State<LoadFailedScreen> with SubmitMixin {
  @override
  Widget build(BuildContext context) {
    final session = context.read<Session>();
    return AuthScaffold(
      title: 'KlinikKu',
      children: [
        Text('Tidak dapat memuat akun', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text('Periksa koneksi internet Anda, lalu coba lagi.'),
        const SizedBox(height: 24),
        ErrorText(error),
        PrimaryButton(key: const Key('submit'), label: 'Coba lagi', busy: busy, onPressed: () => submit(session.refresh)),
        const SizedBox(height: 8),
        LinkButton(label: 'Keluar', onPressed: busy ? null : () => submit(session.signOut)),
      ],
    );
  }
}
