import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/errors.dart';
import '../../core/validators.dart';
import '../../data/auth_repository.dart';
import '../../state/session.dart';
import '../../core/widgets.dart';
import 'auth_widgets.dart';

/// Mendaftarkan aplikasi authenticator (TOTP): pindai QR atau salin kunci, lalu masukkan kode.
class MfaEnrollScreen extends StatefulWidget {
  const MfaEnrollScreen({super.key});

  @override
  State<MfaEnrollScreen> createState() => _MfaEnrollScreenState();
}

class _MfaEnrollScreenState extends State<MfaEnrollScreen> with SubmitMixin {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  TotpSetup? _setup;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repo = context.read<AuthRepository>();
    setState(() => _loadError = null);
    try {
      final setup = await repo.enrollTotp();
      if (mounted) setState(() => _setup = setup);
    } catch (e) {
      if (mounted) setState(() => _loadError = toAppException(e).message);
    }
  }

  Future<void> _verify() async {
    final setup = _setup;
    if (setup == null || !_form.currentState!.validate()) return;
    final repo = context.read<AuthRepository>();
    final session = context.read<Session>();
    await submit(() async {
      await repo.verifyTotp(setup.factorId, _code.text);
      await session.refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final setup = _setup;
    return AuthScaffold(
      title: 'Authenticator',
      children: [
        Text('Pasang authenticator', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text('Pindai kode QR dengan Google Authenticator atau aplikasi sejenis, lalu masukkan kode 6 angkanya.'),
        const SizedBox(height: 24),
        if (_loadError != null) ...[
          ErrorText(_loadError),
          PrimaryButton(key: const Key('submit'), label: 'Coba lagi', onPressed: _load),
        ] else if (setup == null)
          const Center(child: CircularProgressIndicator())
        else ...[
          Center(child: QrImageView(data: setup.uri, size: 200, backgroundColor: Colors.white)),
          const SizedBox(height: 16),
          const Text('Atau masukkan kunci ini secara manual:'),
          const SizedBox(height: 4),
          SelectableText(setup.secret, style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontFamily: 'monospace')),
          const SizedBox(height: 24),
          Form(
            key: _form,
            child: TextFormField(
              key: const Key('code'),
              controller: _code,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(labelText: 'Kode dari authenticator', border: OutlineInputBorder()),
              validator: V.code,
              onFieldSubmitted: (_) => _verify(),
            ),
          ),
          ErrorText(error),
          PrimaryButton(key: const Key('submit'), label: 'Aktifkan', busy: busy, onPressed: _verify),
        ],
        const SizedBox(height: 8),
        LinkButton(label: 'Keluar', onPressed: busy ? null : () => context.read<Session>().signOut()),
      ],
    );
  }
}
