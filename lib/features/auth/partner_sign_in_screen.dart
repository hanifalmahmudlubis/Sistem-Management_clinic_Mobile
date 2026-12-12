import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/validators.dart';
import '../../data/auth_repository.dart';
import '../../state/session.dart';
import '../../core/widgets.dart';
import 'auth_widgets.dart';

/// Login mitra (klinik, dokter, admin): email + password, lalu kode authenticator.
class PartnerSignInScreen extends StatefulWidget {
  final bool verified;
  final bool passwordReset;
  const PartnerSignInScreen({super.key, this.verified = false, this.passwordReset = false});

  @override
  State<PartnerSignInScreen> createState() => _PartnerSignInScreenState();
}

class _PartnerSignInScreenState extends State<PartnerSignInScreen> with SubmitMixin {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!_form.currentState!.validate()) return;
    final repo = context.read<AuthRepository>();
    final session = context.read<Session>();
    await submit(() async {
      await repo.signInPartner(_email.text, _password.text);
      await session.refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final needsPassword = context.watch<Session>().stage == SessionStage.needsPasswordSignIn;
    return AuthScaffold(
      title: 'Masuk mitra',
      children: [
        Text('Masuk untuk mitra', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text('Klinik, dokter, dan admin masuk dengan password, lalu kode authenticator.'),
        if (widget.verified)
          const Padding(padding: EdgeInsets.only(top: 12), child: Text('Email terverifikasi. Silakan masuk dengan password Anda.')),
        if (widget.passwordReset)
          const Padding(padding: EdgeInsets.only(top: 12), child: Text('Password berhasil diganti. Silakan masuk dengan password baru.')),
        if (needsPassword)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text('Akun mitra tidak bisa memakai kode email. Masuk dengan password Anda.'),
          ),
        const SizedBox(height: 24),
        Form(
          key: _form,
          child: Column(
            children: [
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
                autofillHints: const [AutofillHints.password],
                decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
                validator: (v) => V.required(v, 'Password'),
                onFieldSubmitted: (_) => _signIn(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ErrorText(error),
        PrimaryButton(key: const Key('submit'), label: 'Masuk', busy: busy, onPressed: _signIn),
        const SizedBox(height: 8),
        LinkButton(label: 'Lupa password', onPressed: () => context.go('/mitra/atur-ulang')),
        LinkButton(label: 'Daftarkan klinik', onPressed: () => context.go('/mitra/daftar')),
        LinkButton(label: 'Saya pasien, masuk tanpa password', onPressed: () => context.go('/masuk')),
        if (needsPassword)
          LinkButton(
            key: const Key('sign_out'),
            label: 'Keluar',
            onPressed: () => context.read<Session>().signOut(),
          ),
      ],
    );
  }
}
