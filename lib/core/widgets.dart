import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/auth_repository.dart';
import 'format.dart';
import 'logic.dart';

/// Membuat stream sekali (bukan di setiap build) dan menangani loading/error/kosong.
/// Stream dibuat ulang hanya saat [deps] berubah.
class StreamView<T> extends StatefulWidget {
  const StreamView({super.key, required this.stream, required this.builder, this.deps = const []});

  final Stream<T> Function() stream;
  final Widget Function(BuildContext context, T data) builder;
  final List<Object?> deps;

  @override
  State<StreamView<T>> createState() => _StreamViewState<T>();
}

class _StreamViewState<T> extends State<StreamView<T>> {
  late Stream<T> _stream = widget.stream();

  @override
  void didUpdateWidget(covariant StreamView<T> old) {
    super.didUpdateWidget(old);
    if (!listEquals(old.deps, widget.deps)) _stream = widget.stream();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<T>(
    stream: _stream,
    builder: (context, snap) {
      if (snap.hasError) return ErrorView(error: snap.error!);
      if (!snap.hasData) {
        return const Center(
          child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
        );
      }
      return widget.builder(context, snap.data as T);
    },
  );
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error});
  final Object error;

  @override
  Widget build(BuildContext context) =>
      EmptyView(icon: Icons.cloud_off_outlined, title: 'Gagal memuat data', message: friendlyError(error));
}

class EmptyView extends StatelessWidget {
  const EmptyView({super.key, required this.icon, required this.title, this.message, this.action});
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: t.colorScheme.outline),
            const SizedBox(height: 12),
            Text(title, style: t.textTheme.titleMedium, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

/// Warna status konsisten di seluruh aplikasi; selalu disertai teks (tidak mengandalkan warna saja).
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final String status;

  static Color colorOf(String s) => switch (s) {
    ApptStatus.pending => const Color(0xFFB45309),
    ApptStatus.confirmed => const Color(0xFF1D4ED8),
    ApptStatus.checkedIn => const Color(0xFF7E22CE),
    ApptStatus.inProgress => const Color(0xFF0E7490),
    ApptStatus.completed => const Color(0xFF047857),
    ApptStatus.cancelled => const Color(0xFFB91C1C),
    _ => const Color(0xFF475569),
  };

  @override
  Widget build(BuildContext context) => Pill(label: ApptStatus.labels[status] ?? status, color: colorOf(status));
}

class Pill extends StatelessWidget {
  const Pill({super.key, required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
    child: Text(
      label,
      style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12),
    ),
  );
}

class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar(this.name, {super.key, this.radius = 22});
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: radius,
      backgroundColor: c.primaryContainer,
      foregroundColor: c.onPrimaryContainer,
      child: Text(
        initials(name),
        style: TextStyle(fontWeight: FontWeight.w700, fontSize: radius * 0.7),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing, this.inset = true});
  final String text;
  final Widget? trailing;
  final bool inset; // false bila induknya sudah ber-padding horizontal

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(inset ? 16 : 0, 20, inset ? 16 : 0, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        ),
        ?trailing,
      ],
    ),
  );
}

class InfoRow extends StatelessWidget {
  const InfoRow({super.key, required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label, value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: t.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: t.textTheme.labelMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                Text(value.isEmpty ? '-' : value, style: t.textTheme.bodyLarge),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class StatCard extends StatelessWidget {
  const StatCard({super.key, required this.icon, required this.label, required this.value, required this.color, this.onTap});
  final IconData icon;
  final String label, value;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(height: 10),
              Text(value, style: t.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
              Text(label, style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tombol dengan indikator loading; mencegah tap ganda saat aksi berjalan.
class LoadingButton extends StatefulWidget {
  const LoadingButton({super.key, required this.label, required this.onPressed, this.icon});
  final String label;
  final IconData? icon;
  final Future<void> Function()? onPressed;

  @override
  State<LoadingButton> createState() => _LoadingButtonState();
}

class _LoadingButtonState extends State<LoadingButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: _busy || widget.onPressed == null ? null : _run,
    icon: _busy
        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
        : Icon(widget.icon ?? Icons.check),
    label: Text(widget.label),
  );
}

void showSnack(BuildContext context, String message, {bool error = false}) {
  final c = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), backgroundColor: error ? c.error : null, behavior: SnackBarBehavior.floating));
}

/// Jalankan aksi async dengan pesan sukses/gagal yang ramah. Mengembalikan true bila sukses.
Future<bool> runAction(BuildContext context, Future<void> Function() action, {String? success}) async {
  try {
    await action();
    if (context.mounted && success != null) showSnack(context, success);
    return true;
  } catch (e) {
    if (context.mounted) showSnack(context, friendlyError(e), error: true);
    return false;
  }
}

Future<bool> confirm(BuildContext context, {required String title, required String message, String ok = 'Ya', bool danger = false}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return res ?? false;
}

/// Dropdown jenis kelamin dipakai di beberapa form.
const genders = {'L': 'Laki-laki', 'P': 'Perempuan'};

Future<DateTime?> pickBirthDate(BuildContext context, DateTime? initial) => showDatePicker(
  context: context,
  initialDate: initial ?? DateTime(1990),
  firstDate: DateTime(1900),
  lastDate: DateTime.now(),
  helpText: 'Tanggal lahir',
);

void push(BuildContext context, Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
