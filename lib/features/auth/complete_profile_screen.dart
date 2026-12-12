import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/validators.dart';
import '../../data/auth_repository.dart';
import '../../state/session.dart';
import '../../core/widgets.dart';
import 'auth_widgets.dart';

/// Langkah sekali setelah login pertama: nama, nomor HP, dan persetujuan data kesehatan.
class CompleteProfileScreen extends StatefulWidget {
  const CompleteProfileScreen({super.key});

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> with SubmitMixin {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _consent = false;
  bool _consentMissing = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final valid = _form.currentState!.validate();
    setState(() => _consentMissing = !_consent);
    if (!valid || !_consent) return;
    final repo = context.read<AuthRepository>();
    final session = context.read<Session>();
    await submit(() async {
      await repo.completeProfile(fullName: _name.text.trim(), phone: _phone.text.trim(), consent: _consent);
      await session.refresh();
    });
  }

  // Akun mitra yang masuk tanpa password tidak bisa jadi akun pasien: keluar dulu, lalu masuk lewat halaman mitra.
  Future<void> _toPartner() async {
    final session = context.read<Session>();
    final router = GoRouter.of(context);
    try {
      await session.signOut();
    } catch (e) {
      if (mounted) setState(() => error = toAppException(e).message);
      return;
    }
    router.go('/mitra/masuk');
  }

  Future<void> _signOut() async {
    final session = context.read<Session>();
    try {
      await session.signOut();
    } catch (e) {
      if (mounted) setState(() => error = toAppException(e).message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AuthScaffold(
      title: 'Lengkapi data',
      children: [
        Text('Satu langkah lagi', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text('Nama dan nomor HP dipakai klinik untuk janji temu Anda.'),
        const SizedBox(height: 24),
        Form(
          key: _form,
          child: Column(
            children: [
              TextFormField(
                key: const Key('name'),
                controller: _name,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.name],
                decoration: const InputDecoration(labelText: 'Nama lengkap', border: OutlineInputBorder()),
                validator: V.name,
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('phone'),
                controller: _phone,
                keyboardType: TextInputType.phone,
                autofillHints: const [AutofillHints.telephoneNumber],
                decoration: const InputDecoration(labelText: 'Nomor HP', border: OutlineInputBorder()),
                validator: V.phone,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        CheckboxListTile(
          key: const Key('consent'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _consent,
          onChanged: busy ? null : (v) => setState(() => _consent = v ?? false),
          title: const Text('Saya setuju data kesehatan saya diproses untuk keperluan janji temu dan pelayanan klinik.'),
        ),
        if (_consentMissing)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text('Persetujuan diperlukan untuk melanjutkan.', style: TextStyle(color: scheme.error)),
          ),
        if (errorCode == 'account_in_use')
          _PartnerAccountNotice(onPartner: _toPartner, onSignOut: _signOut, error: error)
        else
          ErrorText(error),
        PrimaryButton(key: const Key('submit'), label: 'Simpan dan lanjut', busy: busy, onPressed: _save),
      ],
    );
  }
}

class _PartnerAccountNotice extends StatelessWidget {
  final Future<void> Function() onPartner;
  final Future<void> Function() onSignOut;
  final String? error;
  const _PartnerAccountNotice({required this.onPartner, required this.onSignOut, this.error});

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const Key('partner-account-notice'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Akun ini dipakai untuk klinik/dokter. Masuk lewat halaman mitra.'),
            const SizedBox(height: 12),
            if (error != null && error != businessError('account_in_use').message) ErrorText(error),
            PrimaryButton(key: const Key('to-partner'), label: 'Masuk lewat halaman mitra', onPressed: onPartner),
            const SizedBox(height: 8),
            OutlinedButton(key: const Key('sign-out'), onPressed: onSignOut, child: const Text('Keluar')),
          ],
        ),
      ),
    );
  }
}
