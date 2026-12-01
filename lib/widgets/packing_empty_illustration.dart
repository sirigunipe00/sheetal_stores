import 'package:flutter/material.dart';
import 'package:sheetal_stores/core/app_colors.dart';

/// Minimalist flat-vector packing station empty-state illustration for Dashboard.
class PackingEmptyIllustration extends StatelessWidget {
  const PackingEmptyIllustration({super.key, this.size = 190});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _PackingStationPainter()),
    );
  }
}

class _PackingStationPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final circleBg = Paint()..color = const Color(0xFFE6E3EA);
    final white = Paint()..color = Colors.white;
    final lightGrey = Paint()..color = const Color(0xFFD5D2DC);
    final midGrey = Paint()..color = const Color(0xFFB7B3C2);
    final darkGrey = Paint()..color = const Color(0xFF8C869B);
    final boxFront = Paint()..color = const Color(0xFFF3EFEA);
    final boxSide = Paint()..color = const Color(0xFFE4DDD4);
    final boxInside = Paint()..color = const Color(0xFFCBC2B6);
    final accentPink = Paint()..color = AppColors.primary.withValues(alpha: 0.78);
    final accentPurple = Paint()..color = AppColors.purple.withValues(alpha: 0.65);

    // Soft circular backdrop.
    canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.44, circleBg);

    // Overhead store packing shelf / light bar (echoes the balanced top-heavy layout).
    final barPath = Path()
      ..moveTo(w * 0.44, h * 0.08)
      ..lineTo(w * 0.56, h * 0.08)
      ..lineTo(w * 0.56, h * 0.17)
      ..lineTo(w * 0.44, h * 0.17)
      ..close();
    canvas.drawPath(barPath, white);
    for (final y in [0.11, 0.135]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.44, h * y, w * 0.12, h * 0.012),
          const Radius.circular(2),
        ),
        lightGrey,
      );
    }

    // Overhead canopy / packing lamp hood.
    final hoodTop = Path()
      ..moveTo(w * 0.25, h * 0.17)
      ..lineTo(w * 0.75, h * 0.17)
      ..lineTo(w * 0.80, h * 0.24)
      ..lineTo(w * 0.20, h * 0.24)
      ..close();
    canvas.drawPath(hoodTop, white);

    final hoodBottom = Path()
      ..moveTo(w * 0.20, h * 0.24)
      ..lineTo(w * 0.80, h * 0.24)
      ..lineTo(w * 0.73, h * 0.30)
      ..lineTo(w * 0.27, h * 0.30)
      ..close();
    canvas.drawPath(hoodBottom, lightGrey);

    // Subtle soft light strips under canopy.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.33, h * 0.258, w * 0.34, h * 0.02),
        const Radius.circular(4),
      ),
      white,
    );

    // Packing counter top (trapezoid perspective).
    final counterTop = Path()
      ..moveTo(w * 0.16, h * 0.65)
      ..lineTo(w * 0.84, h * 0.65)
      ..lineTo(w * 0.90, h * 0.76)
      ..lineTo(w * 0.10, h * 0.76)
      ..close();
    canvas.drawPath(counterTop, white);

    // Counter front edge.
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(w * 0.10, h * 0.76, w * 0.80, h * 0.09),
        bottomLeft: const Radius.circular(8),
        bottomRight: const Radius.circular(8),
      ),
      lightGrey,
    );

    // Subtle drawer handles on the packing counter.
    for (final cx in [0.30, 0.50, 0.70]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(w * cx, h * 0.805), width: w * 0.10, height: h * 0.016),
          const Radius.circular(4),
        ),
        midGrey,
      );
    }

    // Soft shadow under the packing box.
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.45, h * 0.715), width: w * 0.42, height: h * 0.055),
      Paint()..color = const Color(0xFFD9D5E0),
    );

    // Open cardboard packing box body.
    final boxRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.27, h * 0.47, w * 0.36, h * 0.24),
      const Radius.circular(4),
    );
    canvas.drawRRect(boxRect, boxFront);

    // Box side shading strip.
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(w * 0.56, h * 0.47, w * 0.07, h * 0.24),
        topRight: const Radius.circular(4),
        bottomRight: const Radius.circular(4),
      ),
      boxSide,
    );

    // Open box interior opening.
    final openTop = Path()
      ..moveTo(w * 0.27, h * 0.47)
      ..lineTo(w * 0.33, h * 0.41)
      ..lineTo(w * 0.57, h * 0.41)
      ..lineTo(w * 0.63, h * 0.47)
      ..close();
    canvas.drawPath(openTop, boxInside);

    // Left open flap.
    final leftFlap = Path()
      ..moveTo(w * 0.27, h * 0.47)
      ..lineTo(w * 0.19, h * 0.42)
      ..lineTo(w * 0.26, h * 0.37)
      ..lineTo(w * 0.33, h * 0.41)
      ..close();
    canvas.drawPath(leftFlap, boxSide);

    // Right open flap.
    final rightFlap = Path()
      ..moveTo(w * 0.63, h * 0.47)
      ..lineTo(w * 0.71, h * 0.42)
      ..lineTo(w * 0.64, h * 0.37)
      ..lineTo(w * 0.57, h * 0.41)
      ..close();
    canvas.drawPath(rightFlap, boxFront);

    // Small ice cream tub peeking inside the open box.
    final tubBody = Path()
      ..moveTo(w * 0.38, h * 0.40)
      ..lineTo(w * 0.52, h * 0.40)
      ..lineTo(w * 0.50, h * 0.47)
      ..lineTo(w * 0.40, h * 0.47)
      ..close();
    canvas.drawPath(tubBody, white);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.365, h * 0.375, w * 0.17, h * 0.032),
        const Radius.circular(4),
      ),
      accentPink,
    );

    // Shipping label + barcode lines on front of box.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.31, h * 0.53, w * 0.16, h * 0.10),
        const Radius.circular(3),
      ),
      white,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.33, h * 0.555, w * 0.10, h * 0.015),
        const Radius.circular(2),
      ),
      accentPurple,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.33, h * 0.585, w * 0.12, h * 0.013),
        const Radius.circular(2),
      ),
      midGrey,
    );

    // Small packing tape roll sitting on the right side of the counter.
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.74, h * 0.705), width: w * 0.15, height: h * 0.045),
      Paint()..color = const Color(0xFFD9D5E0),
    );
    canvas.drawCircle(Offset(w * 0.74, h * 0.65), w * 0.068, accentPink);
    canvas.drawCircle(Offset(w * 0.74, h * 0.65), w * 0.034, white);
    canvas.drawCircle(Offset(w * 0.74, h * 0.65), w * 0.022, darkGrey);

    // Tiny tape tail.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.74, h * 0.695, w * 0.09, h * 0.02),
        const Radius.circular(2),
      ),
      accentPink,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
