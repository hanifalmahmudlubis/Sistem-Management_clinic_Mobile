import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/validators.dart';
import '../../data/auth_repository.dart';
import '../../state/session.dart';
import '../../core/widgets.dart';
import 'auth_widgets.dart';

/// Kode authenticator pada setiap login baru mitra.
class MfaChallengeScreen extends StatefulWidget {
  const MfaChallengeScreen({super.key});

  @override
  State<MfaChallengeScreen> createState() => _MfaChallengeScreenState();
}

class _MfaChallengeScreenState extends State<MfaChallengeScreen> with SubmitMixin {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final session = context.read<Session>();
    final factorId = session.totpFactorId;
    if (factorId == null || !_form.currentState!.validate()) return;
    final repo = context.read<AuthRepository>();
    await submit(() async {
      await repo.verifyTotp(factorId, _code.text);
      await session.refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Kode authenticator',
      children: [
        Text('Masukkan kode authenticator', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text('Buka aplikasi authenticator Anda dan masukkan kode 6 angka untuk KlinikKu.'),
        const SizedBox(height: 24),
        Form(
          key: _form,
          child: TextFormField(
            key: const Key('code'),
            controller: _code,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: const InputDecoration(labelText: 'Kode 6 angka', border: OutlineInputBorder()),
            validator: V.code,
            onFieldSubmitted: (_) => _verify(),
          ),
        ),
        ErrorText(error),
        PrimaryButton(key: const Key('submit'), label: 'Verifikasi', busy: busy, onPressed: _verify),
        const SizedBox(height: 8),
        LinkButton(label: 'Keluar', onPressed: busy ? null : () => context.read<Session>().signOut()),
      ],
    );
  }
}
