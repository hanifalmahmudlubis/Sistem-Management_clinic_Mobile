import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Kerangka layar auth: dipusatkan, lebar dibatasi, bisa digulir.
class AuthScaffold extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const AuthScaffold({super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, Gap.xl),
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const LogoMark(size: 40),
                    const SizedBox(width: Gap.md),
                    Flexible(child: Text('KlinikKu', style: Theme.of(context).textTheme.titleLarge)),
                  ],
                ),
                const SizedBox(height: Gap.xl),
                AppCard(
                  padding: const EdgeInsets.all(Gap.xl),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tautan teks dengan area sentuh minimal 48dp.
class LinkButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  const LinkButton({super.key, required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    onPressed: onPressed,
    child: Text(label, textAlign: TextAlign.center),
  );
}

class ErrorText extends StatelessWidget {
  final String? message;
  const ErrorText(this.message, {super.key});

  @override
  Widget build(BuildContext context) {
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(message!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
    );
  }
}

/// Mencegah ketukan ganda dan mengubah galat apa pun menjadi pesan aman.
mixin SubmitMixin<T extends StatefulWidget> on State<T> {
  bool busy = false;
  String? error;
  String? errorCode;

  Future<void> submit(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
      errorCode = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        final err = toAppException(e);
        setState(() {
          error = err.message;
          errorCode = err.code;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}
