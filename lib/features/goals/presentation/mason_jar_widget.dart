import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Real drawn glass Mason Jar visualization supporting both Liquid & Coin fills.
class MasonJarVisual extends StatelessWidget {
  const MasonJarVisual({
    super.key,
    required this.current,
    required this.capacity,
    this.style = 'liquid', // 'liquid' | 'coins'
    this.color = const Color(0xFF0866FF),
    this.width = 76,
    this.height = 96,
    this.label,
  });

  final int current;
  final int capacity;
  final String style;
  final Color color;
  final double width;
  final double height;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final safeCap = capacity <= 0 ? 1 : capacity;
    final ratio = (current / safeCap).clamp(0.0, 1.0);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(width, height),
            painter: _MasonJarPainter(
              ratio: ratio,
              current: current,
              capacity: safeCap,
              isCoins: style == 'coins',
              fillColor: color,
              isDark: isDark,
            ),
          ),
          Positioned(
            bottom: height * 0.14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: (isDark ? Colors.black : Colors.white)
                    .withValues(alpha: 0.78),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                label ?? '$current/$safeCap',
                style: TextStyle(
                  fontSize: width < 90 ? 10 : 12,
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

class _MasonJarPainter extends CustomPainter {
  _MasonJarPainter({
    required this.ratio,
    required this.current,
    required this.capacity,
    required this.isCoins,
    required this.fillColor,
    required this.isDark,
  });

  final double ratio;
  final int current;
  final int capacity;
  final bool isCoins;
  final Color fillColor;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final neckLeft = w * 0.24;
    final neckRight = w * 0.76;
    final lidHeight = h * 0.10;
    final neckBottom = h * 0.17;
    final bodyTop = h * 0.23;
    final bodyBottom = h * 0.96;
    final bodyLeft = w * 0.12;
    final bodyRight = w * 0.88;
    final cornerR = w * 0.16;

    // 1. Mason jar glass body path
    final jarPath = Path()
      ..moveTo(neckLeft, neckBottom)
      ..lineTo(neckRight, neckBottom)
      ..quadraticBezierTo(bodyRight, neckBottom + h * 0.04, bodyRight, bodyTop + cornerR * 0.4)
      ..lineTo(bodyRight, bodyBottom - cornerR)
      ..quadraticBezierTo(bodyRight, bodyBottom, bodyRight - cornerR, bodyBottom)
      ..lineTo(bodyLeft + cornerR, bodyBottom)
      ..quadraticBezierTo(bodyLeft, bodyBottom, bodyLeft, bodyBottom - cornerR)
      ..lineTo(bodyLeft, bodyTop + cornerR * 0.4)
      ..quadraticBezierTo(bodyLeft, neckBottom + h * 0.04, neckLeft, neckBottom)
      ..close();

    // Subtle glass backdrop fill
    canvas.drawPath(
      jarPath,
      Paint()
        ..color = (isDark ? Colors.white : const Color(0xFF0866FF))
            .withValues(alpha: isDark ? 0.06 : 0.05),
    );

    // 2. Clipped interior content (Liquid wave OR Stacked Coins)
    canvas.save();
    canvas.clipPath(jarPath);

    final fillAreaTop = bodyTop + 2;
    final fillAreaHeight = bodyBottom - fillAreaTop;

    if (isCoins) {
      final shownCoins = math.min(current, 24);
      final coinR = (bodyRight - bodyLeft) * 0.135;
      const cols = 3;
      final spacingX = (bodyRight - bodyLeft - coinR * 2) / (cols - 1);
      for (var i = 0; i < shownCoins; i++) {
        final col = i % cols;
        final row = i ~/ cols;
        final cx = bodyLeft + coinR + col * spacingX;
        final cy = bodyBottom - coinR - row * (coinR * 1.45);
        if (cy < fillAreaTop) break;
        canvas.drawCircle(
          Offset(cx, cy),
          coinR * 0.92,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFDE047), Color(0xFFF59E0B)],
            ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: coinR)),
        );
        canvas.drawCircle(
          Offset(cx, cy),
          coinR * 0.92,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1
            ..color = const Color(0xFFB45309),
        );
      }
      // Subtle ambient shimmer behind coins
      if (ratio > 0) {
        final shimmerTop = bodyBottom - fillAreaHeight * ratio;
        canvas.drawRect(
          Rect.fromLTRB(bodyLeft, shimmerTop, bodyRight, bodyBottom),
          Paint()
            ..color = const Color(0xFFF59E0B).withValues(alpha: 0.14),
        );
      }
    } else if (ratio > 0) {
      final waterTop = bodyBottom - fillAreaHeight * ratio;
      final liquidPath = Path()
        ..moveTo(bodyLeft, waterTop)
        ..quadraticBezierTo(
          bodyLeft + (bodyRight - bodyLeft) * 0.25,
          waterTop - h * 0.025,
          (bodyLeft + bodyRight) * 0.5,
          waterTop,
        )
        ..quadraticBezierTo(
          bodyLeft + (bodyRight - bodyLeft) * 0.75,
          waterTop + h * 0.025,
          bodyRight,
          waterTop,
        )
        ..lineTo(bodyRight, bodyBottom)
        ..lineTo(bodyLeft, bodyBottom)
        ..close();

      canvas.drawPath(
        liquidPath,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              fillColor.withValues(alpha: 0.72),
              fillColor,
            ],
          ).createShader(
            Rect.fromLTRB(bodyLeft, waterTop, bodyRight, bodyBottom),
          ),
      );
    }

    // Measurement ticks inside left glass edge
    final tickPaint = Paint()
      ..color = (isDark ? Colors.white : const Color(0xFF334155))
          .withValues(alpha: 0.25)
      ..strokeWidth = 1.1;
    for (final frac in [0.25, 0.5, 0.75]) {
      final ty = bodyBottom - fillAreaHeight * frac;
      canvas.drawLine(
        Offset(bodyLeft + 3, ty),
        Offset(bodyLeft + 11, ty),
        tickPaint,
      );
    }

    canvas.restore();

    // 3. Glass Jar Outline
    canvas.drawPath(
      jarPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = isDark
            ? Colors.white.withValues(alpha: 0.45)
            : const Color(0xFF64748B),
    );

    // Specular vertical glass highlight on left
    canvas.drawLine(
      Offset(bodyLeft + w * 0.09, bodyTop + h * 0.08),
      Offset(bodyLeft + w * 0.09, bodyBottom - cornerR * 0.8),
      Paint()
        ..color = Colors.white.withValues(alpha: isDark ? 0.22 : 0.65)
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    // 4. Metallic Screw Lid at top
    final lidRect = RRect.fromRectAndRadius(
      Rect.fromLTRB(
        neckLeft - w * 0.03,
        h * 0.04,
        neckRight + w * 0.03,
        h * 0.04 + lidHeight,
      ),
      const Radius.circular(5),
    );
    canvas.drawRRect(
      lidRect,
      Paint()
        ..shader = LinearGradient(
          colors: isDark
              ? const [Color(0xFF475569), Color(0xFF94A3B8), Color(0xFF334155)]
              : const [Color(0xFF94A3B8), Color(0xFFE2E8F0), Color(0xFF64748B)],
        ).createShader(lidRect.outerRect),
    );
    canvas.drawRRect(
      lidRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = isDark ? Colors.white38 : const Color(0xFF475569),
    );
  }

  @override
  bool shouldRepaint(covariant _MasonJarPainter old) =>
      old.ratio != ratio ||
      old.current != current ||
      old.capacity != capacity ||
      old.isCoins != isCoins ||
      old.fillColor != fillColor ||
      old.isDark != isDark;
}
