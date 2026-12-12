import 'package:flutter/material.dart';

import 'errors.dart';
import 'theme.dart';

export 'cards.dart';

/// Memuat, kosong, gagal ("Coba lagi"), atau isi. Dipakai di setiap daftar.
class AsyncView<T> extends StatelessWidget {
  final AsyncSnapshot<T> snapshot;
  final Widget Function(BuildContext, T) builder;
  final bool Function(T)? isEmpty;
  final String emptyTitle;
  final String emptyMessage;
  final VoidCallback onRetry;

  const AsyncView({
    super.key,
    required this.snapshot,
    required this.builder,
    required this.onRetry,
    this.isEmpty,
    this.emptyTitle = 'Belum ada data',
    this.emptyMessage = '',
  });

  @override
  Widget build(BuildContext context) {
    if (snapshot.hasError) {
      return ErrorState(
        message: toAppException(snapshot.error!).message,
        onAction: onRetry,
      );
    }
    if (snapshot.connectionState != ConnectionState.done || !snapshot.hasData) {
      return const Padding(
        padding: EdgeInsets.all(Gap.xxl),
        child: Center(
          child: CircularProgressIndicator(semanticsLabel: 'Memuat'),
        ),
      );
    }
    final data = snapshot.data as T;
    if (isEmpty?.call(data) ?? false) {
      return EmptyState(
        icon: Icons.search_off_outlined,
        title: emptyTitle,
        message: emptyMessage,
      );
    }
    return builder(context, data);
  }
}

/// Pesan tengah layar: ikon di lingkaran biru muda, judul, penjelasan, dan satu aksi opsional.
class MessageView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  const MessageView({
    super.key,
    required this.icon,
    required this.title,
    this.message = '',
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = t.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Gap.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: s.secondaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(Gap.lg),
                  child: Icon(icon, size: 32, color: s.secondary),
                ),
              ),
              const SizedBox(height: Gap.lg),
              Text(
                title,
                style: t.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              if (message.isNotEmpty) ...[
                const SizedBox(height: Gap.sm),
                Text(
                  message,
                  style: t.textTheme.bodyMedium?.copyWith(
                    color: s.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              if (actionLabel != null) ...[
                const SizedBox(height: Gap.xl),
                FilledButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Daftar/tampilan kosong: bahasa biasa, satu aksi opsional.
class EmptyState extends MessageView {
  const EmptyState({
    super.key,
    super.icon = Icons.inbox_outlined,
    required super.title,
    super.message,
    super.actionLabel,
    super.onAction,
  });
}

/// Gagal memuat: selalu menawarkan "Coba lagi".
class ErrorState extends MessageView {
  const ErrorState({
    super.key,
    super.icon = Icons.cloud_off_outlined,
    super.title = 'Gagal memuat',
    super.message,
    super.actionLabel = 'Coba lagi',
    super.onAction,
  });
}

enum StatusTone { good, warn, neutral, danger, info }

/// Status = ikon + teks (+ warna). Tidak pernah hanya warna.
class StatusPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final StatusTone tone;
  const StatusPill({
    super.key,
    required this.label,
    required this.icon,
    this.tone = StatusTone.neutral,
  });

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (bg, fg) = switch (tone) {
      StatusTone.good => (s.primaryContainer, dark ? s.primary : AppColors.forest),
      StatusTone.warn => (
        dark ? AppColors.warnSoftDark : AppColors.warnSoft,
        dark ? AppColors.warnDark : AppColors.warn,
      ),
      StatusTone.danger => (
        dark ? AppColors.dangerSoftDark : AppColors.dangerSoft,
        dark ? AppColors.dangerDark : AppColors.danger,
      ),
      StatusTone.info => (s.primaryContainer, dark ? s.primary : AppColors.forest),
      StatusTone.neutral => (
        s.surfaceContainerHighest,
        s.onSurfaceVariant,
      ),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: tone == StatusTone.neutral ? Border.all(color: s.outline) : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.xs + 1),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: Gap.xs + 2),
            Flexible(
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nama lama (dipakai di banyak layar mitra).
typedef StatusLabel = StatusPill;

/// Tombol utama: mengunci diri selama [onPressed] berjalan (mencegah ketukan ganda).
/// [busy] dari luar (mis. layar lain sedang memproses) ikut mengunci dan menampilkan indikator.
class PrimaryButton extends StatefulWidget {
  final String label;
  final Future<void> Function()? onPressed;
  final IconData? icon;
  final bool busy;
  const PrimaryButton({super.key, required this.label, required this.onPressed, this.icon, this.busy = false});

  @override
  State<PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<PrimaryButton> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final working = _busy || widget.busy;
    final enabled = widget.onPressed != null && !working;
    final child = working
        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
        : Text(widget.label, textAlign: TextAlign.center);
    final style = FilledButton.styleFrom(minimumSize: const Size.fromHeight(48));
    return widget.icon == null || working
        ? FilledButton(style: style, onPressed: enabled ? _run : null, child: child)
        : FilledButton.icon(style: style, onPressed: enabled ? _run : null, icon: Icon(widget.icon), label: child);
  }
}

/// Tengah dan batasi lebar isi pada layar lebar.
class ContentWidth extends StatelessWidget {
  final Widget child;
  const ContentWidth({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: contentMaxWidth),
      child: child,
    ),
  );
}
