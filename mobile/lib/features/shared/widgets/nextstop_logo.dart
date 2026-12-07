import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';

/// Emblema oficial de NextStop acompañado por su nombre.
class NextStopLogo extends StatelessWidget {
  final double size;
  const NextStopLogo({super.key, this.size = 48});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size * 1.28,
          height: size,
          child: Image.asset(
            'assets/images/nextstop_mark.png',
            fit: BoxFit.contain,
          ),
        ),
        SizedBox(height: size * .06),
        RichText(
          text: TextSpan(
            children: [
              TextSpan(
                text: 'Next',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: size * 0.48,
                  color: AppTheme.negro,
                ),
              ),
              TextSpan(
                text: 'Stop',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: size * 0.48,
                  color: AppTheme.rojo,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
