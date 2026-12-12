import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'theme.dart';

const _notch = 11.0; // jari-jari lekuk perforasi
const _ticketColor = AppColors.forest;
const _onTicket = Colors.white;
const _onTicketSoft = Color(0xFFCFE3D5); // 5,9:1 di atas forest

/// Tiket antrean: SATU-SATUNYA elemen tebal di aplikasi. Latar hijau tentara, angka besar sebagai pahlawan,
/// garis perforasi dengan dua lekuk setengah lingkaran, lalu kode booking + QR di bawahnya.
///
/// [hero] adalah nomor antrean (bila sudah check-in) atau jam janji; [heroCaption] menjelaskannya.
class QueueTicket extends StatelessWidget {
  final String heroCaption;
  final String hero;
  final String doctor;
  final String clinic;
  final String when;
  final String? bookingCode;
  final VoidCallback? onTap;

  const QueueTicket({
    super.key,
    required this.heroCaption,
    required this.hero,
    required this.doctor,
    required this.clinic,
    required this.when,
    this.bookingCode,
    this.onTap,
  });

  String get _summary =>
      'Tiket janji. $heroCaption: $hero. $doctor, $clinic. $when.'
      '${bookingCode == null ? '' : ' Kode booking $bookingCode.'}';

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final top = Padding(
      padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.xl, Gap.xl, Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            heroCaption,
            style: t.labelLarge?.copyWith(color: _onTicketSoft),
          ),
          const SizedBox(height: Gap.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              hero,
              maxLines: 1,
              style: AppText.ticketHero.copyWith(color: _onTicket),
            ),
          ),
          const SizedBox(height: Gap.lg),
          Text(doctor, style: t.titleMedium?.copyWith(color: _onTicket)),
          const SizedBox(height: Gap.xs),
          Text(clinic, style: t.bodyMedium?.copyWith(color: _onTicketSoft)),
          const SizedBox(height: Gap.xs),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.event_outlined,
                  size: 16,
                  color: _onTicketSoft,
                ),
              ),
              const SizedBox(width: Gap.xs + 2),
              Expanded(
                child: Text(
                  when,
                  key: const Key('visit-time'),
                  style: t.bodyMedium?.copyWith(
                    color: _onTicket,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    final code = bookingCode;
    final bottom = code == null
        ? null
        : Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xl, Gap.lg, Gap.lg),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(Radii.card),
              ),
              child: Padding(
                padding: const EdgeInsets.all(Gap.md),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Kode booking',
                            style: t.labelLarge?.copyWith(
                              color: AppColors.muted,
                            ),
                          ),
                          const SizedBox(height: Gap.xs),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: SelectableText(
                              code,
                              key: const Key('booking-code'),
                              maxLines: 1,
                              style: t.titleLarge?.copyWith(
                                color: AppColors.ink,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: Gap.md),
                    QrImageView(
                      data: code,
                      size: 64,
                      padding: EdgeInsets.zero,
                      backgroundColor: Colors.white,
                    ),
                  ],
                ),
              ),
            ),
          );

    Widget ticket = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipPath(
          clipper: _PieceClipper(top: true, hasBottom: bottom != null),
          child: ColoredBox(
            color: _ticketColor,
            child: SizedBox(width: double.infinity, child: top),
          ),
        ),
        if (bottom != null)
          // Menimpa 1px agar tidak ada garis tipis (antialias) di sambungan perforasi.
          Transform.translate(
            offset: const Offset(0, -1),
            child: ClipPath(
              clipper: const _PieceClipper(top: false, hasBottom: true),
              child: CustomPaint(
                foregroundPainter: const _DashPainter(),
                child: ColoredBox(
                  color: _ticketColor,
                  child: SizedBox(width: double.infinity, child: bottom),
                ),
              ),
            ),
          ),
      ],
    );
    if (onTap != null) {
      ticket = Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.ticket),
          ),
          child: ticket,
        ),
      );
    }
    ticket = Semantics(
      container: true,
      button: onTap != null,
      label: _summary,
      child: ExcludeSemantics(child: ticket),
    );
    if (reduce) return ticket;
    // Satu-satunya gerak: tiket muncul dengan pudar singkat.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      builder: (context, v, child) => Opacity(opacity: v, child: child),
      child: ticket,
    );
  }
}

/// Potongan atas (sudut atas membulat, lekuk di tepi bawah) atau bawah (lekuk di tepi atas, sudut bawah membulat).
class _PieceClipper extends CustomClipper<Path> {
  final bool top;
  final bool hasBottom;
  const _PieceClipper({required this.top, required this.hasBottom});

  @override
  Path getClip(Size size) {
    const r = Radii.ticket;
    final w = size.width, h = size.height;
    final rect = Path();
    if (top) {
      rect.addRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(0, 0, w, h),
          topLeft: const Radius.circular(r),
          topRight: const Radius.circular(r),
          bottomLeft: hasBottom ? Radius.zero : const Radius.circular(r),
          bottomRight: hasBottom ? Radius.zero : const Radius.circular(r),
        ),
      );
      if (!hasBottom) return rect;
      final holes = Path()
        ..addOval(Rect.fromCircle(center: Offset(0, h), radius: _notch))
        ..addOval(Rect.fromCircle(center: Offset(w, h), radius: _notch));
      return Path.combine(PathOperation.difference, rect, holes);
    }
    rect.addRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(0, 0, w, h),
        bottomLeft: const Radius.circular(r),
        bottomRight: const Radius.circular(r),
      ),
    );
    final holes = Path()
      ..addOval(Rect.fromCircle(center: const Offset(0, 0), radius: _notch))
      ..addOval(Rect.fromCircle(center: Offset(w, 0), radius: _notch));
    return Path.combine(PathOperation.difference, rect, holes);
  }

  @override
  bool shouldReclip(_PieceClipper old) =>
      old.top != top || old.hasBottom != hasBottom;
}

/// Garis putus-putus perforasi di tepi atas potongan bawah.
class _DashPainter extends CustomPainter {
  const _DashPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _onTicketSoft.withValues(alpha: 0.7)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    const dash = 6.0, gap = 6.0;
    var x = _notch + Gap.md;
    final end = size.width - _notch - Gap.md;
    while (x < end) {
      canvas.drawLine(Offset(x, 1), Offset((x + dash).clamp(0, end), 1), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => false;
}
