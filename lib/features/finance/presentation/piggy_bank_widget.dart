import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Translucent sculpted Glass/Ceramic Piggy Bank modeled on MasonJarVisual:
/// fills interior with rising liquid wave + stacked shiny gold ₹ coins!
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
    final w = size == 'small' ? 68.0 : (size == 'large' ? 124.0 : 88.0);
    final h = size == 'small' ? 56.0 : (size == 'large' ? 100.0 : 72.0);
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
                  color: (isDark ? Colors.black : Colors.white).withValues(alpha: 0.88),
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

  Path _buildPigPath(double w, double h) {
    return Path()
      ..moveTo(w * 0.20, h * 0.54)
      ..cubicTo(w * 0.20, h * 0.34, w * 0.34, h * 0.24, w * 0.52, h * 0.24)
      ..cubicTo(w * 0.68, h * 0.24, w * 0.79, h * 0.34, w * 0.82, h * 0.48)
      ..lineTo(w * 0.88, h * 0.48)
      ..cubicTo(w * 0.92, h * 0.48, w * 0.94, h * 0.51, w * 0.94, h * 0.56)
      ..lineTo(w * 0.94, h * 0.60)
      ..cubicTo(w * 0.94, h * 0.65, w * 0.92, h * 0.68, w * 0.88, h * 0.68)
      ..lineTo(w * 0.81, h * 0.68)
      ..cubicTo(w * 0.78, h * 0.77, w * 0.70, h * 0.82, w * 0.52, h * 0.82)
      ..cubicTo(w * 0.33, h * 0.82, w * 0.20, h * 0.72, w * 0.20, h * 0.54)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final pigPath = _buildPigPath(w, h);

    // Dropping coin into top slot when funded
    if (progress > 0 && progress < 1 && !isBroken) {
      final coinCenter = Offset(w * 0.52, h * 0.11);
      final coinR = w * 0.055;
      canvas.drawCircle(
        coinCenter,
        coinR,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFFFDE047), Color(0xFFF59E0B)],
          ).createShader(Rect.fromCircle(center: coinCenter, radius: coinR)),
      );
      canvas.drawCircle(
        coinCenter,
        coinR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = const Color(0xFFB45309),
      );
    }

    // Back ear
    final ear = Path()
      ..moveTo(w * 0.35, h * 0.27)
      ..lineTo(w * 0.28, h * 0.12)
      ..lineTo(w * 0.44, h * 0.24)
      ..close();
    canvas.drawPath(ear, Paint()..color = color.withValues(alpha: 0.22));
    canvas.drawPath(
      ear,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // Curly tail
    final tail = Path()
      ..moveTo(w * 0.20, h * 0.52)
      ..cubicTo(w * 0.12, h * 0.46, w * 0.10, h * 0.58, w * 0.16, h * 0.58);
    canvas.drawPath(
      tail,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );

    // Subtle glass backdrop fill (just like MasonJarVisual)
    canvas.drawPath(
      pigPath,
      Paint()
        ..color = (isDark ? Colors.white : color)
            .withValues(alpha: isDark ? 0.08 : 0.08),
    );

    // Clipped Interior: Wavy liquid + Stacked Gold Coins
    canvas.save();
    canvas.clipPath(pigPath);
    final bodyBottom = h * 0.82;
    final bodyTop = h * 0.25;
    final fillHeight = (bodyBottom - bodyTop) * progress;
    if (fillHeight > 0) {
      canvas.drawRect(
        Rect.fromLTRB(w * 0.18, bodyBottom - fillHeight, w * 0.95, bodyBottom + 2),
        Paint()..color = color.withValues(alpha: 0.68),
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(w * 0.52, bodyBottom - fillHeight),
          width: w * 0.56,
          height: h * 0.06,
        ),
        Paint()..color = Colors.white.withValues(alpha: 0.35),
      );
    }

    final coinCount = math.min(12, progress > 0 ? math.max(1, (progress * 12).round()) : 0);
    final coinR = w * 0.052;
    for (var i = 0; i < coinCount; i++) {
      final col = i % 4;
      final row = i ~/ 4;
      final cx = w * 0.33 + col * (coinR * 2.2);
      final cy = bodyBottom - coinR - row * (coinR * 1.4);
      canvas.drawCircle(
        Offset(cx, cy),
        coinR,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFDE047), Color(0xFFF59E0B)],
          ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: coinR)),
      );
      canvas.drawCircle(
        Offset(cx, cy),
        coinR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..color = const Color(0xFFB45309),
      );
    }
    canvas.restore();

    // Crisp outer pig outline
    canvas.drawPath(
      pigPath,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );

    // Legs
    for (final lx in [w * 0.32, w * 0.62]) {
      final leg = RRect.fromRectAndRadius(
        Rect.fromLTWH(lx, h * 0.80, w * 0.08, h * 0.11),
        const Radius.circular(3.5),
      );
      canvas.drawRRect(leg, Paint()..color = color.withValues(alpha: 0.22));
      canvas.drawRRect(
        leg,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }

    // Top Coin Slot
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.44, h * 0.22, w * 0.17, h * 0.04),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFF1E293B),
    );

    // Glossy Shine Highlight
    canvas.drawArc(
      Rect.fromLTWH(w * 0.28, h * 0.31, w * 0.28, h * 0.18),
      math.pi,
      math.pi * 0.65,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    // Eye & nostrils
    canvas.drawCircle(
      Offset(w * 0.74, h * 0.45),
      w * 0.025,
      Paint()..color = const Color(0xFF0F172A),
    );
    canvas.drawCircle(Offset(w * 0.90, h * 0.55), w * 0.012, Paint()..color = color);
    canvas.drawCircle(Offset(w * 0.90, h * 0.60), w * 0.012, Paint()..color = color);

    if (isBroken) {
      final crack = Path()
        ..moveTo(w * 0.48, h * 0.26)
        ..lineTo(w * 0.54, h * 0.42)
        ..lineTo(w * 0.46, h * 0.55)
        ..lineTo(w * 0.55, h * 0.76);
      canvas.drawPath(
        crack,
        Paint()
          ..color = const Color(0xFFEF4444)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6,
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
    final isGood = decision == 'good';
    return Icon(
      Icons.eco_rounded,
      size: size,
      color: isGood ? const Color(0xFF16A36A) : const Color(0xFF92400E),
    );
  }
}
