import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../data/clinic_repository.dart';
import '../../state/session.dart';
import 'auth_widgets.dart';

/// Dokter menghubungkan akun mitranya (password + authenticator) dengan kode undangan dari klinik.
class DoctorInviteScreen extends StatefulWidget {
  const DoctorInviteScreen({super.key});

  @override
  State<DoctorInviteScreen> createState() => _DoctorInviteScreenState();
}

class _DoctorInviteScreenState extends State<DoctorInviteScreen> with SubmitMixin {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  static String _normalize(String v) => v.toUpperCase().replaceAll(RegExp(r'[\s\-]'), '');

  Future<void> _accept() async {
    if (!_form.currentState!.validate()) return;
    final repo = context.read<ClinicRepository>();
    final session = context.read<Session>();
    final code = _normalize(_code.text);
    await submit(() async {
      await repo.acceptInvite(code);
      await session.refresh();
      if (mounted) context.go('/');
    });
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Saya dokter',
      children: [
        Text('Hubungkan akun dokter', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text(
          'Masukkan kode undangan 8 karakter dari klinik. Kode hanya berlaku untuk akun dengan email yang '
          'didaftarkan klinik, berlaku 7 hari, dan sekali pakai.',
        ),
        const SizedBox(height: 24),
        Form(
          key: _form,
          child: TextFormField(
            key: const Key('code'),
            controller: _code,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            maxLength: 9,
            decoration: const InputDecoration(labelText: 'Kode undangan', border: OutlineInputBorder()),
            validator: (v) =>
                RegExp(r'^[A-Z0-9]{8}$').hasMatch(_normalize(v ?? '')) ? null : 'Kode terdiri dari 8 huruf/angka',
            onFieldSubmitted: (_) => _accept(),
          ),
        ),
        const SizedBox(height: 16),
        ErrorText(error),
        PrimaryButton(key: const Key('submit'), label: 'Hubungkan akun', busy: busy, onPressed: _accept),
        const SizedBox(height: 8),
        LinkButton(label: 'Keluar', onPressed: () => context.read<Session>().signOut()),
      ],
    );
  }
}
