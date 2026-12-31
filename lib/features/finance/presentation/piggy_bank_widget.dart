import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Cute, soft rounded translucent ceramic Piggy Bank graphic matching MithHQ's
/// PiggyBankGraphic: floppy curved ear, rounded chubby body, rosy cheek, double
/// snout nostrils, curly tail, top slot with dropping ₹ coin, wavy fill & coins.
class PiggyBankGraphic extends StatelessWidget {
  const PiggyBankGraphic({
    super.key,
    required this.color,
    this.size = 'medium',
    this.progress = 0.0,
    this.isBroken = false,
    this.label,
  });

  final Color color;
  final String size; // small, medium, large
  final double progress; // 0..1
  final bool isBroken;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final w = size == 'small' ? 72.0 : (size == 'large' ? 132.0 : 94.0);
    final h = size == 'small' ? 58.0 : (size == 'large' ? 104.0 : 74.0);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      width: w,
      height: h,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(w, h),
            painter: _PiggyPainter(
              color: color,
              progress: progress.clamp(0.0, 1.0),
              isBroken: isBroken,
              isDark: isDark,
            ),
          ),
          if (label != null)
            Positioned(
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: (isDark ? Colors.black : Colors.white).withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: color.withValues(alpha: 0.35)),
                ),
                child: Text(
                  label!,
                  style: TextStyle(
                    fontSize: size == 'large' ? 11.5 : 9.5,
                    fontWeight: FontWeight.w900,
                    color: isDark ? Colors.white : const Color(0xFF0B1426),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PiggyPainter extends CustomPainter {
  _PiggyPainter({
    required this.color,
    required this.progress,
    required this.isBroken,
    required this.isDark,
  });

  final Color color;
  final double progress;
  final bool isBroken;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Smooth chubby oval body + integrated snout profile on the right
    final bodyRect = Rect.fromCenter(
      center: Offset(w * 0.48, h * 0.56),
      width: w * 0.62,
      height: h * 0.52,
    );
    final bodyRRect = RRect.fromRectAndRadius(bodyRect, Radius.circular(h * 0.26));
    final bodyClip = Path()..addRRect(bodyRRect);

    // Subtle ambient ground shadow
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.50, h * 0.91),
        width: w * 0.56,
        height: h * 0.08,
      ),
      Paint()..color = color.withValues(alpha: 0.14),
    );

    // Back trotter legs (peeking slightly behind front legs)
    for (final lx in [w * 0.30, w * 0.60]) {
      final backLeg = RRect.fromRectAndRadius(
        Rect.fromLTWH(lx, h * 0.74, w * 0.08, h * 0.14),
        Radius.circular(w * 0.04),
      );
      canvas.drawRRect(backLeg, Paint()..color = color.withValues(alpha: 0.18));
      canvas.drawRRect(
        backLeg,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // Back ear (soft rounded folded silhouette behind top curve)
    final backEar = Path()
      ..moveTo(w * 0.60, h * 0.32)
      ..quadraticBezierTo(w * 0.66, h * 0.18, w * 0.72, h * 0.26)
      ..quadraticBezierTo(w * 0.70, h * 0.34, w * 0.65, h * 0.37)
      ..close();
    canvas.drawPath(backEar, Paint()..color = color.withValues(alpha: 0.18));
    canvas.drawPath(
      backEar,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    // Dropping ₹ gold coin above the coin slot
    if (!isBroken) {
      final coinCenter = Offset(w * 0.45, h * 0.16);
      final coinR = w * 0.068;
      canvas.drawCircle(
        coinCenter,
        coinR,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFEF08A), Color(0xFFF59E0B), Color(0xFFB45309)],
          ).createShader(Rect.fromCircle(center: coinCenter, radius: coinR)),
      );
      canvas.drawCircle(
        coinCenter,
        coinR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = const Color(0xFF92400E),
      );
      final tp = TextPainter(
        text: TextSpan(
          text: '₹',
          style: TextStyle(
            fontSize: coinR * 1.2,
            fontWeight: FontWeight.w900,
            color: const Color(0xFF78350F),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(coinCenter.dx - tp.width / 2, coinCenter.dy - tp.height / 2));
    }

    // Curly spring pig tail on left side
    final tail = Path()
      ..moveTo(w * 0.18, h * 0.54)
      ..cubicTo(w * 0.10, h * 0.50, w * 0.09, h * 0.40, w * 0.15, h * 0.42)
      ..cubicTo(w * 0.20, h * 0.44, w * 0.14, h * 0.54, w * 0.08, h * 0.48);
    canvas.drawPath(
      tail,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );

    // Translucent ceramic body sheen
    canvas.drawRRect(
      bodyRRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            (isDark ? Colors.white : color).withValues(alpha: isDark ? 0.12 : 0.07),
            color.withValues(alpha: 0.18),
          ],
        ).createShader(bodyRect),
    );

    // Clipped interior: wavy liquid fill + stacked gold coins
    canvas.save();
    canvas.clipPath(bodyClip);
    final bodyBottom = bodyRect.bottom;
    final bodyTop = bodyRect.top;
    final fillHeight = (bodyBottom - bodyTop) * progress;
    if (fillHeight > 0) {
      final waveTop = bodyBottom - fillHeight;
      final wavePath = Path()
        ..moveTo(bodyRect.left, bodyBottom)
        ..lineTo(bodyRect.left, waveTop)
        ..quadraticBezierTo(
          bodyRect.left + bodyRect.width * 0.25,
          waveTop - 3,
          bodyRect.left + bodyRect.width * 0.5,
          waveTop,
        )
        ..quadraticBezierTo(
          bodyRect.left + bodyRect.width * 0.75,
          waveTop + 3,
          bodyRect.right,
          waveTop,
        )
        ..lineTo(bodyRect.right, bodyBottom)
        ..close();
      canvas.drawPath(wavePath, Paint()..color = color.withValues(alpha: 0.72));
    }

    final coinCount =
        math.min(10, progress > 0 ? math.max(1, (progress * 10).round()) : 0);
    final innerCoinRx = w * 0.048;
    for (var i = 0; i < coinCount; i++) {
      final col = i % 5;
      final row = i ~/ 5;
      final cx = bodyRect.left + w * 0.12 + col * (innerCoinRx * 1.9);
      final cy = bodyBottom - w * 0.055 - row * (w * 0.075);
      canvas.drawCircle(
        Offset(cx, cy),
        innerCoinRx,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFEF08A), Color(0xFFF59E0B)],
          ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: innerCoinRx)),
      );
      canvas.drawCircle(
        Offset(cx, cy),
        innerCoinRx,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9
          ..color = const Color(0xFFB45309),
      );
    }
    canvas.restore();

    // Rounded snout capsule protruding cleanly on the right
    final snoutRRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.73, h * 0.48, w * 0.15, h * 0.19),
      Radius.circular(w * 0.07),
    );
    canvas.drawRRect(
      snoutRRect,
      Paint()..color = isDark ? const Color(0xFF1E293B) : Colors.white,
    );
    canvas.drawRRect(
      snoutRRect,
      Paint()..color = color.withValues(alpha: 0.24),
    );
    canvas.drawRRect(
      snoutRRect,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
    // Double nostrils inside snout
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.79, h * 0.56), width: w * 0.025, height: h * 0.045),
      Paint()..color = color,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.83, h * 0.56), width: w * 0.025, height: h * 0.045),
      Paint()..color = color,
    );

    // Front trotter legs
    for (final lx in [w * 0.24, w * 0.54]) {
      final frontLeg = RRect.fromRectAndRadius(
        Rect.fromLTWH(lx, h * 0.77, w * 0.09, h * 0.13),
        Radius.circular(w * 0.04),
      );
      canvas.drawRRect(
        frontLeg,
        Paint()..color = isDark ? const Color(0xFF1E293B) : Colors.white,
      );
      canvas.drawRRect(frontLeg, Paint()..color = color.withValues(alpha: 0.22));
      canvas.drawRRect(
        frontLeg,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }

    // Crisp outer pig body contour
    canvas.drawRRect(
      bodyRRect,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );

    // Cute folded foreground rounded pig ear (curving softly forward, NO spike!)
    final frontEar = Path()
      ..moveTo(w * 0.53, h * 0.34)
      ..quadraticBezierTo(w * 0.56, h * 0.20, w * 0.65, h * 0.27)
      ..quadraticBezierTo(w * 0.66, h * 0.35, w * 0.59, h * 0.38)
      ..close();
    canvas.drawPath(
      frontEar,
      Paint()..color = isDark ? const Color(0xFF1E293B) : Colors.white,
    );
    canvas.drawPath(frontEar, Paint()..color = color.withValues(alpha: 0.24));
    canvas.drawPath(
      frontEar,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9,
    );

    // Top coin slot
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(w * 0.45, h * 0.305), width: w * 0.18, height: h * 0.045),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFF1E293B),
    );

    // Rosy cheek blush + cute sparkle eye
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.64, h * 0.58), width: w * 0.09, height: h * 0.06),
      Paint()..color = const Color(0xFFF472B6).withValues(alpha: 0.36),
    );
    canvas.drawCircle(
      Offset(w * 0.67, h * 0.46),
      w * 0.028,
      Paint()..color = const Color(0xFF0F172A),
    );
    canvas.drawCircle(
      Offset(w * 0.677, h * 0.45),
      w * 0.010,
      Paint()..color = Colors.white,
    );

    // Glossy ceramic highlight arc
    canvas.drawArc(
      Rect.fromLTWH(w * 0.24, h * 0.35, w * 0.22, h * 0.14),
      math.pi,
      math.pi * 0.65,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );

    if (isBroken) {
      final crack = Path()
        ..moveTo(w * 0.44, h * 0.32)
        ..lineTo(w * 0.50, h * 0.46)
        ..lineTo(w * 0.42, h * 0.60)
        ..lineTo(w * 0.51, h * 0.78);
      canvas.drawPath(
        crack,
        Paint()
          ..color = const Color(0xFFEF4444)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PiggyPainter old) =>
      old.color != color ||
      old.progress != progress ||
      old.isBroken != isBroken ||
      old.isDark != isDark;
}

class DecisionLeafIcon extends StatelessWidget {
  const DecisionLeafIcon({
    super.key,
    required this.decision,
    this.size = 20,
  });

  final String decision; // 'good' | 'bad'
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _DecisionLeafPainter(isGood: decision == 'good'),
    );
  }
}

class _DecisionLeafPainter extends CustomPainter {
  _DecisionLeafPainter({required this.isGood});

  final bool isGood;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    if (isGood) {
      // Plump, vibrant upright fresh green leaf with dewy sheen
      final leaf = Path()
        ..moveTo(w * 0.20, h * 0.80)
        ..cubicTo(w * 0.14, h * 0.42, w * 0.42, h * 0.14, w * 0.86, h * 0.14)
        ..cubicTo(w * 0.84, h * 0.60, w * 0.56, h * 0.86, w * 0.20, h * 0.80)
        ..close();
      canvas.drawPath(
        leaf,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFF4ADE80), Color(0xFF16A34A), Color(0xFF15803D)],
          ).createShader(Rect.fromLTWH(0, 0, w, h)),
      );
      canvas.drawPath(
        leaf,
        Paint()
          ..color = const Color(0xFF14532D)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.075
          ..strokeJoin = StrokeJoin.round,
      );
      // Fresh stem + midrib vein
      final vein = Path()
        ..moveTo(w * 0.10, h * 0.90)
        ..quadraticBezierTo(w * 0.44, h * 0.56, w * 0.72, h * 0.28);
      canvas.drawPath(
        vein,
        Paint()
          ..color = const Color(0xFFDCFCE7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.065
          ..strokeCap = StrokeCap.round,
      );
    } else {
      // Withered, dry, curled, jagged fallen brown leaf (drooping downward)
      final dry = Path()
        ..moveTo(w * 0.18, h * 0.18) // broken dry stem top-left
        ..lineTo(w * 0.30, h * 0.30)
        ..cubicTo(w * 0.48, h * 0.18, w * 0.64, h * 0.26, w * 0.68, h * 0.40)
        ..lineTo(w * 0.80, h * 0.44) // crisp notch
        ..lineTo(w * 0.70, h * 0.54)
        ..cubicTo(w * 0.84, h * 0.66, w * 0.84, h * 0.80, w * 0.78, h * 0.90) // drooping curled tip
        ..cubicTo(w * 0.58, h * 0.84, w * 0.44, h * 0.72, w * 0.38, h * 0.82) // torn gap
        ..lineTo(w * 0.34, h * 0.66)
        ..cubicTo(w * 0.20, h * 0.60, h * 0.14, h * 0.44, w * 0.24, h * 0.34)
        ..close();

      canvas.drawPath(
        dry,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFD97706), Color(0xFF92400E), Color(0xFF5C2D0C)],
          ).createShader(Rect.fromLTWH(0, 0, w, h)),
      );
      canvas.drawPath(
        dry,
        Paint()
          ..color = const Color(0xFF451A03)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.075
          ..strokeJoin = StrokeJoin.round,
      );
      // Cracked brittle veins
      final cracks = Path()
        ..moveTo(w * 0.24, h * 0.24)
        ..quadraticBezierTo(w * 0.50, h * 0.52, w * 0.75, h * 0.86)
        ..moveTo(w * 0.46, h * 0.48)
        ..lineTo(w * 0.62, h * 0.36)
        ..moveTo(w * 0.54, h * 0.60)
        ..lineTo(w * 0.38, h * 0.68);
      canvas.drawPath(
        cracks,
        Paint()
          ..color = const Color(0xFF451A03).withValues(alpha: 0.75)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.055
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DecisionLeafPainter old) => old.isGood != isGood;
}

class DecisionLeafBadge extends StatelessWidget {
  const DecisionLeafBadge({
    super.key,
    required this.decision,
    this.size = 16,
  });

  final String decision; // 'good' | 'bad' | 'none'
  final double size;

  @override
  Widget build(BuildContext context) {
    if (decision != 'good' && decision != 'bad') return const SizedBox.shrink();
    return DecisionLeafIcon(decision: decision, size: size);
  }
}
