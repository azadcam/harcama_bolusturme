import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../constants/app_strings.dart';
import '../theme/app_theme.dart';

/// Sabitlenen "B · Bölünen sikke" marka logosu.
/// Sol yarı zümrüt (`#0F766E`), sağ yarı altın (`#FBBF24`).
class OrtakLogo extends StatelessWidget {
  const OrtakLogo({
    super.key,
    this.size = 64,
    this.showSurfaceDisc = false,
    this.surfaceColor,
  });

  final double size;
  final bool showSurfaceDisc;
  final Color? surfaceColor;

  @override
  Widget build(BuildContext context) {
    final onAccent = context.appColors.onAccent;
    final resolvedSurface = surfaceColor ?? context.appColors.surfaceCard;

    return Semantics(
      image: true,
      label: AppStrings.brandLogoSemantics,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: OrtakLogoPainter(
            leftColor: AppTheme.emerald,
            rightColor: AppTheme.gold,
            leftArcColor: onAccent.withValues(alpha: 0.28),
            rightArcColor: AppTheme.emerald.withValues(alpha: 0.28),
            showSurfaceDisc: showSurfaceDisc,
            surfaceColor: resolvedSurface,
          ),
        ),
      ),
    );
  }
}

class OrtakLogoPainter extends CustomPainter {
  const OrtakLogoPainter({
    this.leftColor = AppTheme.emerald,
    this.rightColor = AppTheme.gold,
    this.leftArcColor,
    this.rightArcColor,
    this.showSurfaceDisc = false,
    this.surfaceColor,
    this.coinScale = 0.88,
  });

  final Color leftColor;
  final Color rightColor;
  final Color? leftArcColor;
  final Color? rightArcColor;
  final bool showSurfaceDisc;
  final Color? surfaceColor;
  final double coinScale;

  static const double _tiltRadians = -16 * math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final dimension = math.min(size.width, size.height);
    if (dimension <= 0) return;

    final center = Offset(size.width / 2, size.height / 2);

    if (showSurfaceDisc && surfaceColor != null) {
      final discPaint = Paint()
        ..color = surfaceColor!
        ..style = PaintingStyle.fill
        ..isAntiAlias = true;
      canvas.drawCircle(center, dimension * 0.5, discPaint);
    }

    final radius = (dimension / 2) * coinScale;
    final halfGap = radius * (3.5 / 44.0);
    final innerRadius = radius * (33.5 / 44.0);
    final arcStrokeWidth = radius * (2.4 / 44.0);

    final sweepOffset = math.asin((halfGap / radius).clamp(0.0, 0.99));
    final halfSweep = math.pi - (2 * sweepOffset);

    final coinRect = Rect.fromCircle(center: Offset.zero, radius: radius);
    final innerRect = Rect.fromCircle(center: Offset.zero, radius: innerRadius);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(_tiltRadians);

    // Sol yarı: Marka Zümrüdü
    final leftPath = Path()
      ..arcTo(coinRect, math.pi / 2 + sweepOffset, halfSweep, true)
      ..close();
    canvas.drawPath(
      leftPath,
      Paint()
        ..color = leftColor
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );

    // Sağ yarı: Altın
    final rightPath = Path()
      ..arcTo(coinRect, -math.pi / 2 + sweepOffset, halfSweep, true)
      ..close();
    canvas.drawPath(
      rightPath,
      Paint()
        ..color = rightColor
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );

    // İç sikke yay detayları (minimalist)
    final innerSweep = 136 * math.pi / 180;
    final leftArcStart = 112 * math.pi / 180;
    final rightArcStart = -68 * math.pi / 180;

    if (leftArcColor != null) {
      canvas.drawArc(
        innerRect,
        leftArcStart,
        innerSweep,
        false,
        Paint()
          ..color = leftArcColor!
          ..style = PaintingStyle.stroke
          ..strokeWidth = arcStrokeWidth
          ..strokeCap = StrokeCap.round
          ..isAntiAlias = true,
      );
    }

    if (rightArcColor != null) {
      canvas.drawArc(
        innerRect,
        rightArcStart,
        innerSweep,
        false,
        Paint()
          ..color = rightArcColor!
          ..style = PaintingStyle.stroke
          ..strokeWidth = arcStrokeWidth
          ..strokeCap = StrokeCap.round
          ..isAntiAlias = true,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant OrtakLogoPainter oldDelegate) {
    return oldDelegate.leftColor != leftColor ||
        oldDelegate.rightColor != rightColor ||
        oldDelegate.leftArcColor != leftArcColor ||
        oldDelegate.rightArcColor != rightArcColor ||
        oldDelegate.showSurfaceDisc != showSurfaceDisc ||
        oldDelegate.surfaceColor != surfaceColor ||
        oldDelegate.coinScale != coinScale;
  }
}
