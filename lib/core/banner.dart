import 'package:flutter/material.dart';

import 'theme.dart';

/// Banner hijau gelap: judul, satu baris penjelas, tombol panah oranye bulat di kiri bawah, ilustrasi gambar sendiri
/// di kanan bawah (disembunyikan bila sempit atau teks besar). Seluruh banner adalah satu target ketuk.
class PromoBanner extends StatelessWidget {
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onAction;
  const PromoBanner({
    super.key,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return Semantics(
      container: true,
      button: true,
      label: '$actionLabel. $title. $subtitle',
      child: ExcludeSemantics(
        child: Material(
          color: AppColors.deep,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.banner)),
          child: InkWell(
            onTap: onAction,
            child: LayoutBuilder(
              builder: (context, c) {
                final showArt = c.maxWidth >= 300 && scale <= 1.3;
                return Padding(
                  padding: const EdgeInsets.all(Gap.edge),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: t.titleLarge?.copyWith(color: AppColors.onBrand)),
                      const SizedBox(height: Gap.xs),
                      Text(
                        subtitle,
                        style: t.bodySmall?.copyWith(color: AppColors.onBrand.withValues(alpha: 0.85)),
                      ),
                      const SizedBox(height: Gap.md),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const DecoratedBox(
                            decoration: BoxDecoration(color: AppColors.orange, shape: BoxShape.circle),
                            child: SizedBox(
                              width: 56,
                              height: 56,
                              child: Icon(Icons.arrow_forward_rounded, color: AppColors.onBrand, size: 28),
                            ),
                          ),
                          const Spacer(),
                          if (showArt) const SizedBox(width: 84, height: 84, child: CustomPaint(painter: _ClinicPainter())),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Bangunan klinik abstrak dengan tanda silang medis dan dua daun, dalam hijau muda.
class _ClinicPainter extends CustomPainter {
  const _ClinicPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final fill = Paint()..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(w * 0.5, h * 0.55), w * 0.46, fill..color = AppColors.forest);
    final leaf = Paint()..color = const Color(0xFF3E8A5E);
    canvas.save();
    canvas.translate(w * 0.14, h * 0.78);
    canvas.rotate(-0.7);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: w * 0.16, height: h * 0.34), leaf);
    canvas.restore();
    canvas.save();
    canvas.translate(w * 0.88, h * 0.72);
    canvas.rotate(0.7);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: w * 0.14, height: h * 0.3), leaf);
    canvas.restore();
    final body = RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.24, h * 0.32, w * 0.52, h * 0.56), Radius.circular(w * 0.06));
    canvas.drawRRect(body, fill..color = AppColors.mint);
    final win = Paint()..color = const Color(0xFF9FC8AE);
    for (final dx in [0.32, 0.56]) {
      for (final dy in [0.44, 0.58]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * dx, h * dy, w * 0.12, h * 0.09), Radius.circular(w * 0.02)),
          win,
        );
      }
    }
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(w * 0.43, h * 0.72, w * 0.14, h * 0.16),
        topLeft: Radius.circular(w * 0.07),
        topRight: Radius.circular(w * 0.07),
      ),
      Paint()..color = AppColors.forest,
    );
    final cross = Paint()..color = AppColors.orange;
    final cx = w * 0.5, cy = h * 0.2, a = w * 0.07, b = w * 0.022;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(cx, cy), width: a * 2, height: b * 2), Radius.circular(b)), cross);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(cx, cy), width: b * 2, height: a * 2), Radius.circular(b)), cross);
  }

  @override
  bool shouldRepaint(_ClinicPainter old) => false;
}
