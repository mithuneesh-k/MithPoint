import 'package:flutter/material.dart';

class PiggyBankGraphic extends StatelessWidget {
  const PiggyBankGraphic({
    super.key,
    required this.color,
    this.size = 'medium',
    this.progress = 0.0,
    this.isBroken = false,
  });

  final Color color;
  final String size; // small, medium, large
  final double progress; // 0..1
  final bool isBroken;

  @override
  Widget build(BuildContext context) {
    final dim = size == 'small' ? 52.0 : (size == 'large' ? 84.0 : 66.0);
    return SizedBox(
      width: dim,
      height: dim,
      child: CustomPaint(
        painter: _PiggyPainter(
          color: color,
          progress: progress.clamp(0.0, 1.0),
          isBroken: isBroken,
        ),
      ),
    );
  }
}

class _PiggyPainter extends CustomPainter {
  _PiggyPainter({
    required this.color,
    required this.progress,
    required this.isBroken,
  });

  final Color color;
  final double progress;
  final bool isBroken;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final bodyRect = Rect.fromCenter(
      center: Offset(w * 0.48, h * 0.54),
      width: w * 0.68,
      height: h * 0.52,
    );

    // Fill inside body
    canvas.save();
    canvas.clipPath(Path()..addOval(bodyRect));
    final tintPaint = Paint()..color = color.withValues(alpha: 0.14);
    canvas.drawRect(bodyRect, tintPaint);

    if (progress > 0) {
      final fillTop = bodyRect.bottom - bodyRect.height * progress;
      final fillPaint = Paint()..color = color.withValues(alpha: 0.45);
      canvas.drawRect(
        Rect.fromLTRB(bodyRect.left, fillTop, bodyRect.right, bodyRect.bottom),
        fillPaint,
      );
    }
    canvas.restore();

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6;

    // Ear
    final ear = Path()
      ..moveTo(w * 0.34, h * 0.32)
      ..lineTo(w * 0.25, h * 0.18)
      ..lineTo(w * 0.42, h * 0.26)
      ..close();
    canvas.drawPath(ear, Paint()..color = color.withValues(alpha: 0.85));

    // Body outline
    canvas.drawOval(bodyRect, stroke);

    // Coin slot
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.40, h * 0.25, w * 0.16, h * 0.035),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFF1E293B).withValues(alpha: 0.65),
    );

    // Snout
    final snout = Rect.fromCenter(
      center: Offset(w * 0.83, h * 0.54),
      width: w * 0.14,
      height: h * 0.18,
    );
    canvas.drawOval(snout, Paint()..color = color.withValues(alpha: 0.24));
    canvas.drawOval(snout, stroke);

    // Eye
    canvas.drawCircle(
      Offset(w * 0.66, h * 0.46),
      w * 0.025,
      Paint()..color = const Color(0xFF0F172A),
    );

    // Legs
    final legPaint = Paint()..color = color.withValues(alpha: 0.85);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.30, h * 0.76, w * 0.08, h * 0.11),
        const Radius.circular(3),
      ),
      legPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.58, h * 0.76, w * 0.08, h * 0.11),
        const Radius.circular(3),
      ),
      legPaint,
    );

    if (isBroken) {
      final crack = Path()
        ..moveTo(w * 0.46, h * 0.30)
        ..lineTo(w * 0.52, h * 0.44)
        ..lineTo(w * 0.45, h * 0.55)
        ..lineTo(w * 0.54, h * 0.72);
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
      old.color != color || old.progress != progress || old.isBroken != isBroken;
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
