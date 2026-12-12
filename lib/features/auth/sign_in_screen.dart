import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/env.dart';
import '../../core/validators.dart';
import '../../data/auth_repository.dart';
import '../../state/session.dart';
import '../../core/widgets.dart';
import 'auth_widgets.dart';

/// Masuk untuk user biasa: Google atau kode email. Tidak ada password.
class SignInScreen extends StatefulWidget {
  final String? next;
  const SignInScreen({super.key, this.next});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> with SubmitMixin {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Map<String, String> get _nextParam => widget.next == null ? const {} : {'next': widget.next!};

  Future<void> _sendCode() async {
    if (!_form.currentState!.validate()) return;
    final repo = context.read<AuthRepository>();
    final email = _email.text.trim();
    await submit(() async {
      await repo.sendEmailCode(email);
      if (!mounted) return;
      context.go(Uri(path: '/masuk/kode', queryParameters: {'email': email, ..._nextParam}).toString());
    });
  }

  Future<void> _google() async {
    final repo = context.read<AuthRepository>();
    final session = context.read<Session>();
    await submit(() async {
      await repo.signInWithGoogle();
      await session.refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Masuk',
      children: [
        Text('Masuk ke KlinikKu', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text('Tanpa password. Kami kirim kode 6 angka ke email Anda.'),
        const SizedBox(height: 24),
        if (Env.googleWebClientId.isNotEmpty) ...[
          OutlinedButton(
            key: const Key('google'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: busy ? null : _google,
            child: const Text('Lanjut dengan Google'),
          ),
          const SizedBox(height: 16),
          const Center(child: Text('atau')),
          const SizedBox(height: 16),
        ],
        Form(
          key: _form,
          child: TextFormField(
            key: const Key('email'),
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
            validator: V.email,
            onFieldSubmitted: (_) => _sendCode(),
          ),
        ),
        const SizedBox(height: 16),
        ErrorText(error),
        PrimaryButton(key: const Key('submit'), label: 'Kirim kode ke email', busy: busy, onPressed: _sendCode),
        const SizedBox(height: 16),
        LinkButton(
          label: 'Saya klinik, dokter, atau admin',
          onPressed: () => context.go(Uri(path: '/mitra/masuk', queryParameters: _nextParam.isEmpty ? null : _nextParam).toString()),
        ),
      ],
    );
  }
}
