import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/safe_next.dart';
import '../../core/widgets.dart';
import '../../state/session.dart';

/// Isi tab yang butuh akun: ajakan masuk untuk tamu, teks sementara untuk user yang sudah masuk.
class AccountGatedTab extends StatelessWidget {
  final String title;
  final String guestTitle;
  final String guestMessage;
  final String signedInMessage;

  /// Isi untuk pengguna yang sudah masuk; tanpa ini, tampil [signedInMessage].
  final WidgetBuilder? signedInBuilder;
  final String location;
  final IconData icon;
  const AccountGatedTab({
    super.key,
    required this.title,
    required this.guestTitle,
    required this.guestMessage,
    required this.signedInMessage,
    this.signedInBuilder,
    required this.location,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final signedIn = context.watch<Session>().stage == SessionStage.ready;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: signedIn
            ? (signedInBuilder?.call(context) ?? MessageView(icon: icon, title: title, message: signedInMessage))
            : MessageView(
                icon: icon,
                title: guestTitle,
                message: guestMessage,
                actionLabel: 'Masuk',
                onAction: () => context.go(signInLocation(location)),
              ),
      ),
    );
  }
}
