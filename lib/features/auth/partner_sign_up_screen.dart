import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/validators.dart';
import '../../data/auth_repository.dart';
import '../../core/widgets.dart';
import 'auth_widgets.dart';

/// Daftar mitra: email + password (minimal 12), verifikasi kode email, lalu masuk ulang dengan password.
class PartnerSignUpScreen extends StatefulWidget {
  const PartnerSignUpScreen({super.key});

  @override
  State<PartnerSignUpScreen> createState() => _PartnerSignUpScreenState();
}

class _PartnerSignUpScreenState extends State<PartnerSignUpScreen> with SubmitMixin {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  bool _awaitingCode = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _signUp() async {
    if (!_form.currentState!.validate()) return;
    final repo = context.read<AuthRepository>();
    await submit(() async {
      await repo.signUpPartner(_email.text, _password.text);
      if (mounted) setState(() => _awaitingCode = true);
    });
  }

  Future<void> _verify() async {
    if (!_form.currentState!.validate()) return;
    final repo = context.read<AuthRepository>();
    await submit(() async {
      await repo.verifyPartnerEmail(_email.text, _code.text);
      if (mounted) context.go('/mitra/masuk?verified=1');
    });
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Daftar mitra',
      children: [
        Text(_awaitingCode ? 'Verifikasi email' : 'Daftarkan klinik', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(
          _awaitingCode
              ? 'Kami mengirim kode 6 angka ke ${_email.text.trim()}. Setelah itu Anda masuk dengan password.'
              : 'Akun mitra memakai password dan kode authenticator.',
        ),
        const SizedBox(height: 24),
        Form(
          key: _form,
          child: Column(
            children: [
              if (!_awaitingCode) ...[
                TextFormField(
                  key: const Key('email'),
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                  validator: V.email,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('password'),
                  controller: _password,
                  obscureText: true,
                  autofillHints: const [AutofillHints.newPassword],
                  decoration: const InputDecoration(labelText: 'Password', helperText: 'Minimal 12 karakter', border: OutlineInputBorder()),
                  validator: V.password,
                ),
              ] else
                TextFormField(
                  key: const Key('code'),
                  controller: _code,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  maxLength: 6,
                  decoration: const InputDecoration(labelText: 'Kode 6 angka', border: OutlineInputBorder()),
                  validator: V.code,
                  onFieldSubmitted: (_) => _verify(),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ErrorText(error),
        PrimaryButton(key: const Key('submit'), label: _awaitingCode ? 'Verifikasi' : 'Daftar', busy: busy, onPressed: _awaitingCode ? _verify : _signUp),
        const SizedBox(height: 8),
        LinkButton(label: 'Sudah punya akun? Masuk', onPressed: () => context.go('/mitra/masuk')),
      ],
    );
  }
}
