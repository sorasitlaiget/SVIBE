import 'package:flutter/material.dart';

import '../core/theme.dart';

class PinkBlobPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // Top-right dark pink blob
    final darkPaint = Paint()..color = SvibeColors.pink;
    final darkPath = Path();
    darkPath.moveTo(size.width * 0.65, -size.height * 0.02);
    darkPath.quadraticBezierTo(
      size.width * 1.15, size.height * 0.05,
      size.width * 1.05, size.height * 0.25,
    );
    darkPath.quadraticBezierTo(
      size.width * 0.95, size.height * 0.42,
      size.width * 0.7, size.height * 0.35,
    );
    darkPath.quadraticBezierTo(
      size.width * 0.5, size.height * 0.3,
      size.width * 0.55, size.height * 0.12,
    );
    darkPath.close();
    canvas.drawPath(darkPath, darkPaint);

    // Top-right light pink blob (overlapping)
    final lightPaint = Paint()..color = SvibeColors.pinkLight;
    final lightPath = Path();
    lightPath.moveTo(size.width * 0.78, -size.height * 0.03);
    lightPath.quadraticBezierTo(
      size.width * 1.1, -size.height * 0.01,
      size.width * 1.08, size.height * 0.15,
    );
    lightPath.quadraticBezierTo(
      size.width * 1.05, size.height * 0.3,
      size.width * 0.82, size.height * 0.22,
    );
    lightPath.quadraticBezierTo(
      size.width * 0.65, size.height * 0.16,
      size.width * 0.72, size.height * 0.03,
    );
    lightPath.close();
    canvas.drawPath(lightPath, lightPaint);

    // Bottom-left dark pink blob
    final darkPath2 = Path();
    darkPath2.moveTo(-size.width * 0.08, size.height * 0.75);
    darkPath2.quadraticBezierTo(
      -size.width * 0.05, size.height * 0.6,
      size.width * 0.15, size.height * 0.65,
    );
    darkPath2.quadraticBezierTo(
      size.width * 0.35, size.height * 0.7,
      size.width * 0.3, size.height * 0.88,
    );
    darkPath2.quadraticBezierTo(
      size.width * 0.25, size.height * 1.05,
      -size.width * 0.05, size.height * 1.02,
    );
    darkPath2.close();
    canvas.drawPath(darkPath2, darkPaint);

    // Bottom-left light pink blob
    final lightPath2 = Path();
    lightPath2.moveTo(-size.width * 0.1, size.height * 0.82);
    lightPath2.quadraticBezierTo(
      size.width * 0.05, size.height * 0.78,
      size.width * 0.12, size.height * 0.85,
    );
    lightPath2.quadraticBezierTo(
      size.width * 0.18, size.height * 0.95,
      size.width * 0.02, size.height * 1.03,
    );
    lightPath2.quadraticBezierTo(
      -size.width * 0.1, size.height * 1.05,
      -size.width * 0.12, size.height * 0.95,
    );
    lightPath2.close();
    canvas.drawPath(lightPath2, lightPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class PinkBlobBackground extends StatelessWidget {
  final Widget child;

  const PinkBlobBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: PinkBlobPainter(),
          ),
        ),
        child,
      ],
    );
  }
}
