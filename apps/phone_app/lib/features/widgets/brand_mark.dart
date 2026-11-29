import 'package:flutter/material.dart';

import '/core/themes/design_tokens.dart';

/// The double-album mark (brand direction A), drawn from the `brandIcon` colours.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = DesignTokens.targetMinSize * 2});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _BrandMarkPainter()),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 100;
    final background = Paint()..color = DesignTokens.brandIconBackground;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(22 * u)),
      background,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(18 * u, 22 * u, 74 * u, 70 * u, Radius.circular(7 * u)),
      Paint()..color = DesignTokens.brandIconRearCard,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(22 * u, 26 * u, 86 * u, 84 * u, Radius.circular(11 * u)),
      background,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(26 * u, 30 * u, 82 * u, 80 * u, Radius.circular(7 * u)),
      Paint()..color = DesignTokens.brandIconFrontCard,
    );
    canvas.drawCircle(Offset(54 * u, 80 * u), 7 * u, background);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
