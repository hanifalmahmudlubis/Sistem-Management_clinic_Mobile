import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../../state/session.dart';

/// Pendaftaran: [asOwner] = pemilik membuat klinik baru; selain itu bergabung dengan kode klinik.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.asOwner});
  final bool asOwner;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _extra = TextEditingController(); // kode klinik atau nama klinik

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _password, _confirm, _extra]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final auth = context.read<Session>().auth;
    final nav = Navigator.of(context);
    final ok = await runAction(context, () async {
      if (widget.asOwner) {
        await auth.registerClinicOwner(
          name: _name.text,
          email: _email.text,
          password: _password.text,
          phone: _phone.text,
          clinicName: _extra.text,
        );
      } else {
        await auth.registerWithCode(name: _name.text, email: _email.text, password: _password.text, phone: _phone.text, code: _extra.text);
      }
    }, success: widget.asOwner ? 'Klinik berhasil dibuat!' : 'Pendaftaran berhasil!');
    if (ok) nav.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.asOwner ? 'Daftarkan Klinik' : 'Daftar Akun')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  color: t.colorScheme.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Icon(widget.asOwner ? Icons.storefront : Icons.info_outline, color: t.colorScheme.onPrimaryContainer),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            widget.asOwner
                                ? 'Anda akan menjadi Pemilik klinik. Setelah daftar, bagikan kode klinik ke staf dan pasien.'
                                : 'Minta kode klinik 6 karakter dari klinik Anda. Staf: setelah daftar, minta pemilik mengubah role Anda.',
                            style: TextStyle(color: t.colorScheme.onPrimaryContainer),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                if (widget.asOwner)
                  TextFormField(
                    controller: _extra,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Nama klinik', prefixIcon: Icon(Icons.local_hospital_outlined)),
                    validator: (v) => V.required(v, 'Nama klinik'),
                  )
                else
                  TextFormField(
                    controller: _extra,
                    textCapitalization: TextCapitalization.characters,
                    maxLength: 6,
                    decoration: const InputDecoration(labelText: 'Kode klinik', prefixIcon: Icon(Icons.qr_code_2), counterText: ''),
                    validator: V.clinicCode,
                  ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  decoration: const InputDecoration(labelText: 'Nama lengkap', prefixIcon: Icon(Icons.person_outline)),
                  validator: (v) => V.required(v, 'Nama'),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  decoration: const InputDecoration(labelText: 'Nomor telepon / WhatsApp', prefixIcon: Icon(Icons.phone_outlined)),
                  validator: V.phone,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.mail_outline)),
                  validator: V.email,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  autofillHints: const [AutofillHints.newPassword],
                  decoration: const InputDecoration(
                    labelText: 'Password',
                    helperText: 'Minimal 8 karakter',
                    prefixIcon: Icon(Icons.lock_outline),
                  ),
                  validator: V.password,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _confirm,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Ulangi password', prefixIcon: Icon(Icons.lock_outline)),
                  validator: (v) => v != _password.text ? 'Password tidak sama' : null,
                ),
                const SizedBox(height: 24),
                LoadingButton(label: widget.asOwner ? 'Buat klinik' : 'Daftar', icon: Icons.check, onPressed: _submit),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
