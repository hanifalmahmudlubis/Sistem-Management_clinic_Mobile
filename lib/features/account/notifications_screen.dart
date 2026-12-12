import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/wib.dart';
import '../../data/patient_repository.dart';
import '../../models/review.dart';

/// Akun > Pemberitahuan: kotak masuk dari server (mis. janji dibatalkan klinik). Mengetuk satu baris
/// menandainya terbaca dan membuka janji terkait.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late Future<List<AppNotification>> _future;
  bool _marking = false;

  @override
  void initState() {
    super.initState();
    _future = context.read<PatientRepository>().notifications();
  }

  void _reload() {
    final next = context.read<PatientRepository>().notifications();
    setState(() {
      _future = next;
    });
  }

  Future<void> _open(AppNotification n) async {
    final repo = context.read<PatientRepository>();
    final router = GoRouter.of(context);
    if (!n.isRead) {
      try {
        await repo.markNotificationsRead(id: n.id);
      } catch (_) {
        // Tetap buka janjinya; tanda baca bisa dicoba lagi nanti.
      }
    }
    if (n.appointmentId != null) {
      await router.push('/janji/${n.appointmentId}');
    }
    if (mounted) _reload();
  }

  Future<void> _markAll() async {
    if (_marking) return;
    final repo = context.read<PatientRepository>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _marking = true);
    try {
      await repo.markNotificationsRead();
      if (mounted) _reload();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(toAppException(e).message)));
    } finally {
      if (mounted) setState(() => _marking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Pemberitahuan')),
      body: SafeArea(
        child: FutureBuilder<List<AppNotification>>(
          future: _future,
          builder: (context, snap) => AsyncView<List<AppNotification>>(
            snapshot: snap,
            onRetry: _reload,
            isEmpty: (l) => l.isEmpty,
            emptyTitle: 'Belum ada pemberitahuan',
            emptyMessage: 'Kabar dari klinik, mis. janji dibatalkan, muncul di sini.',
            builder: (context, list) {
              final unread = list.where((n) => !n.isRead).length;
              return ContentWidth(
                child: ListView(
                  padding: const EdgeInsets.all(Gap.lg),
                  children: [
                    Wrap(
                      spacing: Gap.md,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(unread == 0 ? 'Semua sudah dibaca' : '$unread belum dibaca', key: const Key('unread-count'), style: t.textTheme.titleMedium),
                        if (unread > 0)
                          TextButton(
                            key: const Key('mark-all'),
                            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                            onPressed: _marking ? null : _markAll,
                            child: const Text('Tandai semua dibaca'),
                          ),
                      ],
                    ),
                    for (final n in list)
                      Card(
                        child: InkWell(
                          key: Key('notification-${n.id}'),
                          onTap: () => _open(n),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 48),
                            child: Padding(
                              padding: const EdgeInsets.all(Gap.lg),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(n.isRead ? Icons.mark_email_read_outlined : Icons.mark_email_unread_outlined, semanticLabel: n.isRead ? 'Sudah dibaca' : 'Belum dibaca'),
                                  const SizedBox(width: Gap.md),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(n.title, style: t.textTheme.titleSmall?.copyWith(fontWeight: n.isRead ? null : FontWeight.w800)),
                                        Text(n.body),
                                        Text('${formatWibDate(n.createdAt)}, ${formatWibTime(n.createdAt)} WIB', style: t.textTheme.bodySmall),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
