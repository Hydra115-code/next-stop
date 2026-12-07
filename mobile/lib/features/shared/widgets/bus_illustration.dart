import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';

/// Ilustración del autobús hecha en Canvas (sin imagen externa).
class BusIllustration extends StatelessWidget {
  final double width;
  final bool showX; // muestra ✕ cuando no hay recorrido activo

  const BusIllustration({super.key, this.width = 240, this.showX = false});

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.topRight,
      children: [
        SizedBox(
          width: width,
          height: width * 0.42,
          child: CustomPaint(painter: _BusPainter()),
        ),
        if (showX)
          Positioned(
            right: 0,
            top: 0,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close, color: AppTheme.rojo, size: 22),
            ),
          ),
      ],
    );
  }
}

class _BusPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Carroceria y franja inferior roja.
    final body = Paint()..color = Colors.white;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * .04, h * .12, w * .91, h * .66),
        const Radius.circular(12),
      ),
      body,
    );

    final rojo = Paint()..color = AppTheme.rojo;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * .045, h * .50, w * .90, h * .28),
        const Radius.circular(7),
      ),
      rojo,
    );

    // Ventanas
    final win = Paint()..color = const Color(0xFFB0BEC5);
    for (int i = 0; i < 5; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.08 + i * w * 0.14, h * 0.19, w * 0.115, h * 0.25),
          const Radius.circular(4),
        ),
        win,
      );
    }

    // Puerta
    final door = Paint()..color = const Color(0xFF263238);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.76, h * 0.48, w * 0.105, h * 0.28),
        const Radius.circular(3),
      ),
      door,
    );

    // Parabrisas delantero.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * .83, h * .20, w * .095, h * .24),
        const Radius.circular(5),
      ),
      door,
    );

    // Ruedas y centros.
    final wheel = Paint()..color = const Color(0xFF263238);
    final hub = Paint()..color = const Color(0xFFB7C0C8);
    canvas.drawCircle(Offset(w * 0.22, h * 0.81), h * 0.15, wheel);
    canvas.drawCircle(Offset(w * 0.72, h * 0.81), h * 0.15, wheel);

    final rim = Paint()..color = Colors.white;
    canvas.drawCircle(Offset(w * 0.22, h * 0.81), h * 0.09, rim);
    canvas.drawCircle(Offset(w * 0.72, h * 0.81), h * 0.09, rim);
    canvas.drawCircle(Offset(w * 0.22, h * 0.81), h * 0.05, hub);
    canvas.drawCircle(Offset(w * 0.72, h * 0.81), h * 0.05, hub);
  }

  @override
  bool shouldRepaint(_BusPainter old) => false;
}
