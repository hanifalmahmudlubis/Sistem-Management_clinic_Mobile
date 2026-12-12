import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/validators.dart';
import '../../data/auth_repository.dart';
import '../../core/widgets.dart';
import 'auth_widgets.dart';

/// Pemulihan password mitra: email -> kode 6 angka -> kode + password baru -> masuk ulang.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> with SubmitMixin {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _totp = TextEditingController();
  bool _codeSent = false;
  String? _info;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _totp.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (!_form.currentState!.validate()) return;
    final repo = context.read<AuthRepository>();
    await submit(() async {
      await repo.sendPasswordReset(_email.text);
      if (mounted) setState(() => _codeSent = true);
    });
  }

  Future<void> _resend() async {
    final repo = context.read<AuthRepository>();
    await submit(() async {
      await repo.sendPasswordReset(_email.text);
      if (mounted) setState(() => _info = 'Kode baru sudah dikirim.');
    });
  }

  Future<void> _reset() async {
    if (!_form.currentState!.validate()) return;
    final repo = context.read<AuthRepository>();
    await submit(() async {
      await repo.resetPassword(email: _email.text, code: _code.text, newPassword: _password.text, totpCode: _totp.text);
      if (mounted) context.go('/mitra/masuk?reset=1');
    });
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Atur ulang password',
      children: [
        Text('Lupa password', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(
          _codeSent
              ? 'Kami mengirim kode 6 angka ke ${_email.text.trim()}. Masukkan kode itu dan password baru Anda.'
              : 'Masukkan email akun mitra Anda. Kami kirim kode 6 angka ke email itu.',
        ),
        const SizedBox(height: 24),
        Form(
          key: _form,
          child: Column(
            children: [
              if (!_codeSent)
                TextFormField(
                  key: const Key('email'),
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                  validator: V.email,
                  onFieldSubmitted: (_) => _sendCode(),
                )
              else ...[
                TextFormField(
                  key: const Key('code'),
                  controller: _code,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  maxLength: 6,
                  decoration: const InputDecoration(labelText: 'Kode dari email', border: OutlineInputBorder()),
                  validator: V.code,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: const Key('password'),
                  controller: _password,
                  obscureText: true,
                  autofillHints: const [AutofillHints.newPassword],
                  decoration: const InputDecoration(labelText: 'Password baru', helperText: 'Minimal 12 karakter', border: OutlineInputBorder()),
                  validator: V.password,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('totp'),
                  controller: _totp,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: const InputDecoration(
                    labelText: 'Kode authenticator',
                    helperText: 'Wajib bila akun Anda sudah memasang authenticator',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? null : V.code(v),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_info != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_info!)),
        ErrorText(error),
        PrimaryButton(key: const Key('submit'), label: _codeSent ? 'Ganti password' : 'Kirim kode', busy: busy, onPressed: _codeSent ? _reset : _sendCode),
        const SizedBox(height: 8),
        if (_codeSent) LinkButton(label: 'Kirim ulang kode', onPressed: busy ? null : _resend),
        LinkButton(label: 'Kembali ke masuk', onPressed: () => context.go('/mitra/masuk')),
      ],
    );
  }
}
