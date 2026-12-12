import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/validators.dart';
import '../../data/auth_repository.dart';
import '../../state/session.dart';
import '../../core/widgets.dart';
import 'auth_widgets.dart';

class EmailCodeScreen extends StatefulWidget {
  final String email;
  final String? next;
  const EmailCodeScreen({super.key, required this.email, this.next});

  @override
  State<EmailCodeScreen> createState() => _EmailCodeScreenState();
}

class _EmailCodeScreenState extends State<EmailCodeScreen> with SubmitMixin {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  String? _info;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (!_form.currentState!.validate()) return;
    final repo = context.read<AuthRepository>();
    final session = context.read<Session>();
    await submit(() async {
      await repo.verifyEmailCode(widget.email, _code.text);
      await session.refresh(); // router mengalihkan ke langkah berikutnya atau `next`
    });
  }

  Future<void> _resend() async {
    final repo = context.read<AuthRepository>();
    await submit(() async {
      await repo.sendEmailCode(widget.email);
      if (mounted) setState(() => _info = 'Kode baru sudah dikirim.');
    });
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Masukkan kode',
      children: [
        Text('Cek email Anda', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text('Kami mengirim kode 6 angka ke ${widget.email}.'),
        const SizedBox(height: 24),
        Form(
          key: _form,
          child: TextFormField(
            key: const Key('code'),
            controller: _code,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            maxLength: 6,
            decoration: const InputDecoration(labelText: 'Kode 6 angka', border: OutlineInputBorder()),
            validator: V.code,
            onFieldSubmitted: (_) => _verify(),
          ),
        ),
        const SizedBox(height: 8),
        if (_info != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_info!)),
        ErrorText(error),
        PrimaryButton(key: const Key('submit'), label: 'Masuk', busy: busy, onPressed: _verify),
        const SizedBox(height: 8),
        LinkButton(label: 'Kirim ulang kode', onPressed: busy ? null : _resend),
        LinkButton(
          label: 'Ganti email',
          onPressed: () => context.go(Uri(path: '/masuk', queryParameters: widget.next == null ? null : {'next': widget.next!}).toString()),
        ),
      ],
    );
  }
}
