import 'dart:math';
import 'package:material_ui/material_ui.dart';

/// Procedural PBR-style texture overlay (HeDi, licence-safe, no assets):
/// albedo grain + normal-map-like light/shade speckle + roughness sheen.
/// Painted once per size (RepaintBoundary + shouldRepaint=false), cheap on mobile.
class PbrTexture extends StatelessWidget {
  final double strength;
  const PbrTexture({super.key, this.strength = 1});
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _PbrPainter(strength),
            size: Size.infinite,
          ),
        ),
      );
}

class _PbrPainter extends CustomPainter {
  final double strength;
  _PbrPainter(this.strength);
  @override
  void paint(Canvas canvas, Size size) {
    final rnd = Random(42);
    final light = Paint()..color = Colors.white.withValues(alpha: 0.05 * strength);
    final dark = Paint()..color = Colors.black.withValues(alpha: 0.06 * strength);
    // Grain: paired light/dark specks offset by 1px = embossed normal feel.
    final n = (size.width * size.height / 900).clamp(80, 900).toInt();
    for (var i = 0; i < n; i++) {
      final x = rnd.nextDouble() * size.width;
      final y = rnd.nextDouble() * size.height;
      final r = 0.6 + rnd.nextDouble() * 1.4;
      canvas.drawCircle(Offset(x, y), r, dark);
      canvas.drawCircle(Offset(x - 1, y - 1), r * 0.8, light);
    }
    // Roughness sheen: soft diagonal light falloff.
    final sheen = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.10 * strength),
          Colors.transparent,
          Colors.black.withValues(alpha: 0.08 * strength),
        ],
        stops: const [0, 0.45, 1],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, sheen);
  }

  @override
  bool shouldRepaint(_PbrPainter old) => old.strength != strength;
}
