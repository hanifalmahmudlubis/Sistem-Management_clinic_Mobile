import 'package:flutter/material.dart';

import 'theme.dart';

/// Permukaan dasar: kartu putih, sudut 16, garis 1px, tanpa bayangan. Bila [onTap] ada, riak sentuh terpotong mengikuti sudut.
class AppCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? color;
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(Gap.lg),
    this.color,
  });

  @override
  State<AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<AppCard> {
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = t.colorScheme;
    final dark = t.brightness == Brightness.dark;
    final tappable = widget.onTap != null;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final duration = reduce ? Duration.zero : const Duration(milliseconds: 120);
    final radius = BorderRadius.circular(Radii.card);
    final card = Material(
      color: widget.color ?? s.surfaceContainerHighest,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: radius),
      child: InkWell(
        onTap: widget.onTap,
        onHighlightChanged: tappable ? (v) => setState(() => _pressed = v) : null,
        onFocusChange: tappable ? (v) => setState(() => _focused = v) : null,
        child: Padding(padding: widget.padding, child: widget.child),
      ),
    );
    return AnimatedScale(
      scale: tappable && _pressed ? 0.98 : 1,
      duration: duration,
      curve: Curves.easeOut,
      child: AnimatedContainer(
        duration: duration,
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: dark ? null : (_pressed ? AppColors.cardShadowPressed : AppColors.cardShadow),
          border: _focused
              ? Border.all(color: s.primary, width: 3)
              : (dark ? Border.all(color: s.outlineVariant) : null),
        ),
        child: card,
      ),
    );
  }
}

/// Judul bagian + aksi teks opsional di kanan. Tanpa huruf kapital semua.
class SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  const SectionHeader(this.title, {super.key, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return LayoutBuilder(
      builder: (context, c) => Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: t.textTheme.titleLarge),
            ),
          ),
          if (actionLabel != null)
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: c.maxWidth * 0.45),
              child: TextButton(onPressed: onAction, child: Text(actionLabel!, textAlign: TextAlign.center)),
            ),
        ],
      ),
    );
  }
}

/// Panel info: latar biru muda, ikon biru tua, untuk tips dan pemberitahuan.
class InfoPanel extends StatelessWidget {
  final String message;
  final IconData icon;
  const InfoPanel(this.message, {super.key, this.icon = Icons.info_outline});

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: s.secondaryContainer,
        borderRadius: BorderRadius.circular(Radii.card),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Theme.of(context).brightness == Brightness.dark ? AppColors.orangeDark : AppColors.orange),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: s.onSecondaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Baris kecil ikon + teks (tempat, nilai, dll.), menggantikan teks panjang yang disambung " · ".
class IconText extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? iconColor;
  const IconText(this.icon, this.text, {super.key, this.iconColor});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: iconColor ?? t.colorScheme.onSurfaceVariant),
        const SizedBox(width: Gap.xs),
        Flexible(
          child: Text(
            text,
            style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

/// Tanda logo: persegi hijau tentara bersudut bulat dengan tanda tambah putih (tanpa gambar).
class LogoMark extends StatelessWidget {
  final double size;

  /// Putih dengan tanda hijau, untuk dipakai di atas pita hijau tentara.
  final bool inverse;
  const LogoMark({super.key, this.size = 56, this.inverse = false});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'KlinikKu',
    child: ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: inverse ? Colors.white : AppColors.forest,
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        child: Icon(Icons.add_rounded, color: inverse ? AppColors.forest : Colors.white, size: size * 0.7),
      ),
    ),
  );
}

/// Inisial klinik/dokter (maks 2 huruf), melewati kata umum di depan nama.
String initialsOf(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  const skip = {'klinik', 'utama', 'pratama', 'dr.', 'dr', 'rs'};
  final core = words.where((w) => !skip.contains(w.toLowerCase())).toList();
  final use = core.isEmpty ? words : core;
  if (use.isEmpty) return '?';
  return use.take(2).map((w) => w.characters.first.toUpperCase()).join();
}

/// Kotak inisial biru muda (klinik).
class InitialsTile extends StatelessWidget {
  final String name;
  final double size;
  const InitialsTile(this.name, {super.key, this.size = 56});

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: s.primaryContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          initialsOf(name),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: s.primary,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}


/// Ikon gigi bergaya garis (Material tidak punya ikon gigi): ketebalan 2/24 seperti ikon outlined.
class ToothIcon extends StatelessWidget {
  final double size;
  final Color color;
  const ToothIcon({super.key, this.size = 24, required this.color});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(painter: _ToothPainter(color)),
  );
}

class _ToothPainter extends CustomPainter {
  final Color color;
  const _ToothPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    final p = Path()
      ..moveTo(12 * k, 6.6 * k)
      ..cubicTo(10.8 * k, 5.2 * k, 9.2 * k, 4 * k, 7.6 * k, 4 * k)
      ..cubicTo(5.4 * k, 4 * k, 4 * k, 5.6 * k, 4 * k, 7.8 * k)
      ..cubicTo(4 * k, 10 * k, 5.2 * k, 11.4 * k, 5.6 * k, 13.6 * k)
      ..cubicTo(6 * k, 15.8 * k, 6.2 * k, 19 * k, 7.2 * k, 20 * k)
      ..cubicTo(8.2 * k, 21 * k, 9.2 * k, 20 * k, 9.6 * k, 18.4 * k)
      ..cubicTo(10 * k, 16.8 * k, 10.6 * k, 15.2 * k, 12 * k, 15.2 * k)
      ..cubicTo(13.4 * k, 15.2 * k, 14 * k, 16.8 * k, 14.4 * k, 18.4 * k)
      ..cubicTo(14.8 * k, 20 * k, 15.8 * k, 21 * k, 16.8 * k, 20 * k)
      ..cubicTo(17.8 * k, 19 * k, 18 * k, 15.8 * k, 18.4 * k, 13.6 * k)
      ..cubicTo(18.8 * k, 11.4 * k, 20 * k, 10 * k, 20 * k, 7.8 * k)
      ..cubicTo(20 * k, 5.6 * k, 18.6 * k, 4 * k, 16.4 * k, 4 * k)
      ..cubicTo(14.8 * k, 4 * k, 13.2 * k, 5.2 * k, 12 * k, 6.6 * k)
      ..close();
    canvas.drawPath(
      p,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * k
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_ToothPainter old) => old.color != color;
}
