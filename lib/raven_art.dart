import 'package:material_ui/material_ui.dart';

/// A softly glowing holographic companion, drawn locally without image assets.
class NemoPainter extends CustomPainter {
  const NemoPainter({this.phase = 0});
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.scale(size.width / 180, size.height / 120);
    final bob = phase * 4;
    final center = Offset(90, 57 + bob);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(90, 110), width: 76, height: 9),
      Paint()..color = const Color(0x332AC7E8),
    );
    canvas.drawCircle(
      center,
      39,
      Paint()
        ..shader = const RadialGradient(colors: [
          Color(0x6635D9F5), Color(0x33276CFF), Color(0x0A9D4DFF), Colors.transparent,
        ]).createShader(Rect.fromCircle(center: center, radius: 43)),
    );
    final aura = Paint()
      ..color = const Color(0x773DE6F2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawOval(Rect.fromCenter(center: center, width: 48, height: 61), aura);
    final glow = Paint()
      ..shader = const RadialGradient(colors: [
        Color(0xDDF4FFFF), Color(0xAA76F1FF), Color(0x885B83FF), Color(0x227936E8),
      ], stops: [0, .32, .72, 1]).createShader(Rect.fromCenter(center: center, width: 40, height: 54));
    canvas.drawOval(Rect.fromCenter(center: center, width: 40, height: 54), glow);
    final ribbon = Paint()
      ..color = const Color(0xCCF7FFFF)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final curve = Path()
      ..moveTo(77, 55 + bob)
      ..cubicTo(79, 39 + bob, 101, 39 + bob, 103, 55 + bob)
      ..cubicTo(104, 71 + bob, 83, 74 + bob, 79, 60 + bob);
    canvas.drawPath(curve, ribbon);
    canvas.drawCircle(Offset(75 + phase * 3, 44 + bob), 2, Paint()..color = const Color(0xCCB8FBFF));
    canvas.drawCircle(Offset(105 - phase * 3, 70 + bob), 1.6, Paint()..color = const Color(0xAA9FB8FF));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant NemoPainter old) => phase != old.phase;
}
/// A small, folded-wing raven rendered in a quiet black-and-white palette.
class RavenPerchedPainter extends CustomPainter {
  const RavenPerchedPainter({
    this.blink = 0,
    this.breath = 0,
    this.gaze = 0,
    this.headTurn = 0,
  });

  final double blink;
  final double breath;
  final double gaze;
  final double headTurn;

  static const _black = Color(0xFF111214);
  static const _mid = Color(0xFF45484C);
  static const _silver = Color(0xFFBFC3C7);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 180, size.height / 180);

    // A soft charcoal halo keeps the small bird readable over bright wallpapers.
    final halo = Paint()
      ..shader = const RadialGradient(
        colors: [
          Color(0x66575B60),
          Color(0x44303439),
          Color(0x120D0E10),
          Colors.transparent,
        ],
        stops: [0, .48, .78, 1],
      ).createShader(const Rect.fromLTWH(16, 18, 166, 135));
    canvas.drawOval(const Rect.fromLTWH(16, 18, 166, 135), halo);

    final shadowPaint = Paint()
      ..shader = const RadialGradient(
        colors: [Color(0x33000000), Colors.transparent],
      ).createShader(const Rect.fromLTWH(28, 103, 125, 31));
    canvas.drawOval(const Rect.fromLTWH(28, 103, 125, 31), shadowPaint);

    // A narrow, subtle perch anchors the pose without turning it into a logo.
    final perch = Path()
      ..moveTo(29, 126)
      ..cubicTo(61, 122, 111, 123, 151, 127);
    canvas.drawPath(
      perch,
      Paint()
        ..color = const Color(0xFF777B80)
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );
    canvas.drawPath(
      perch,
      Paint()
        ..color = const Color(0xFF25272A)
        ..strokeWidth = .8
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );

    // Keep the branch still while the bird's chest rises gently at rest.
    canvas.save();
    canvas.translate(0, breath.clamp(-1.8, 1.8));

    // Tail feathers fan back and down, all folded close to the body.
    final tail = Path()
      ..moveTo(69, 87)
      ..cubicTo(54, 82, 38, 75, 23, 67)
      ..cubicTo(29, 84, 41, 99, 62, 108)
      ..cubicTo(71, 105, 77, 99, 80, 92)
      ..close();
    canvas.drawPath(
      tail,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomRight,
          colors: [_mid, _black, Color(0xFF090A0B)],
        ).createShader(const Rect.fromLTWH(20, 64, 62, 49)),
    );
    for (var i = 0; i < 6; i++) {
      final feather = Path()
        ..moveTo(67, 91 + i * 1.8)
        ..quadraticBezierTo(47, 88 + i * 2.5, 27 + i * 2.1, 70 + i * 5.7);
      canvas.drawPath(
        feather,
        Paint()
          ..color = Color.fromARGB(66 - i * 6, 218, 221, 224)
          ..strokeWidth = .8
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke,
      );
    }

    // Rounded body and neck use soft gradients instead of block shapes.
    final body = Path()
      ..moveTo(57, 78)
      ..cubicTo(67, 62, 88, 57, 110, 67)
      ..cubicTo(128, 75, 133, 94, 120, 108)
      ..cubicTo(106, 121, 78, 119, 60, 105)
      ..cubicTo(49, 97, 49, 87, 57, 78)
      ..close();
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF72767B), Color(0xFF34373B), _black],
          stops: [0, .29, 1],
        ).createShader(const Rect.fromLTWH(48, 58, 88, 64)),
    );

    final neck = Path()
      ..moveTo(98, 76)
      ..cubicTo(101, 58, 107, 42, 119, 39)
      ..cubicTo(130, 42, 136, 52, 132, 67)
      ..cubicTo(128, 82, 120, 91, 108, 94)
      ..close();
    canvas.drawPath(
      neck,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF70747A), Color(0xFF2B2E32), _black],
        ).createShader(const Rect.fromLTWH(97, 38, 42, 59)),
    );

    // Folded near wing, layered in curved feather rows.
    final wing = Path()
      ..moveTo(64, 76)
      ..cubicTo(78, 64, 100, 65, 116, 79)
      ..cubicTo(125, 87, 120, 101, 105, 108)
      ..cubicTo(91, 115, 71, 108, 59, 96)
      ..cubicTo(55, 91, 57, 82, 64, 76)
      ..close();
    canvas.drawPath(
      wing,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomRight,
          colors: [Color(0xFF696D72), Color(0xFF26292D), Color(0xFF0D0E0F)],
        ).createShader(const Rect.fromLTWH(54, 63, 76, 51)),
    );
    for (var row = 0; row < 5; row++) {
      final y = 77.0 + row * 5.0;
      final line = Path()
        ..moveTo(64 + row * 1.5, y)
        ..cubicTo(78, y + 7, 98, y + 15, 116 - row * 3.0, y + 12);
      canvas.drawPath(
        line,
        Paint()
          ..color = Color.fromARGB(122 - row * 16, 193, 201, 211)
          ..strokeWidth = 1.05
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke,
      );
    }

    // Let the head turn slowly while the feet and folded wing stay planted.
    canvas.save();
    canvas.translate(126, 55);
    canvas.rotate(headTurn.clamp(-.15, .15));
    canvas.translate(-126, -55);

    // Head, cheek, and a glossy, tapered beak in side profile.
    canvas.drawOval(
      const Rect.fromLTWH(111, 35, 32, 29),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF62666A), Color(0xFF292B2E), _black],
        ).createShader(const Rect.fromLTWH(111, 35, 32, 29)),
    );
    final cheek = Path()
      ..moveTo(113, 53)
      ..cubicTo(120, 57, 129, 59, 137, 57)
      ..cubicTo(133, 69, 123, 75, 111, 70)
      ..close();
    canvas.drawPath(cheek, Paint()..color = const Color(0xFF17181A));

    final beak = Path()
      ..moveTo(139, 46)
      ..cubicTo(147, 45, 155, 47, 162, 50)
      ..cubicTo(155, 52, 149, 57, 140, 58)
      ..cubicTo(143, 54, 143, 50, 139, 46)
      ..close();
    canvas.drawPath(beak, Paint()..color = const Color(0xFF0A0B0C));
    canvas.drawPath(
      Path()
        ..moveTo(143, 48)
        ..quadraticBezierTo(151, 48, 157, 50),
      Paint()
        ..color = const Color(0xFF92969A)
        ..strokeWidth = .8
        ..style = PaintingStyle.stroke,
    );

    // Compress the eye into a narrow lid line during each blink.
    final blinkAmount = blink.clamp(0.0, 1.0).toDouble();
    final eyeOpen = 1 - blinkAmount;
    final eyeHeight = 6.6 * eyeOpen;
    if (eyeHeight > .45) {
      canvas.drawOval(
        Rect.fromCenter(
          center: const Offset(134, 46),
          width: 6.6,
          height: eyeHeight,
        ),
        Paint()..color = _silver,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(135 + gaze.clamp(-2.2, 2.2), 46),
          width: 3.3,
          height: 3.3 * eyeOpen,
        ),
        Paint()..color = _black,
      );
      if (eyeOpen > .35) {
        canvas.drawCircle(
          Offset(135.5 + gaze.clamp(-2.2, 2.2), 45.4),
          .55 * eyeOpen,
          Paint()..color = Colors.white,
        );
      }
    } else {
      canvas.drawLine(
        const Offset(130.7, 46),
        const Offset(137.3, 46),
        Paint()
          ..color = const Color(0xFFD8DADD)
          ..strokeWidth = 1.35
          ..strokeCap = StrokeCap.round,
      );
    }

    // Fine cheek and crown highlights give the feathers a lifelike sheen.
    canvas.drawPath(
      Path()
        ..moveTo(115, 39)
        ..quadraticBezierTo(126, 33, 136, 40),
      Paint()
        ..color = const Color(0xFFB8BCC0)
        ..strokeWidth = .9
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );
    for (var i = 0; i < 4; i++) {
      canvas.drawPath(
        Path()
          ..moveTo(104 + i * 2.7, 76 + i * 2)
          ..quadraticBezierTo(111 + i * 1.2, 81 + i * 2, 117, 85 + i * 2),
        Paint()
          ..color = Color.fromARGB(90 - i * 12, 229, 231, 233)
          ..strokeWidth = .65
          ..style = PaintingStyle.stroke,
      );
    }
    canvas.restore();

    for (var i = 0; i < 7; i++) {
      final x = 67.0 + i * 6.2;
      final y = 86.0 + (i % 2) * 2.4;
      final vane = Path()
        ..moveTo(x, y)
        ..cubicTo(x + 7, y + 4, x + 13, y + 12, x + 19, y + 15);
      canvas.drawPath(
        vane,
        Paint()
          ..color = Color.fromARGB(45 + (i % 3) * 10, 177, 190, 205)
          ..strokeWidth = .7
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke,
      );
    }

    // Feet wrap gently around the perch; they stay tucked and still.
    final feet = Paint()
      ..color = const Color(0xFFB0B4B8)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final x in [88.0, 108.0]) {
      final leg = Path()
        ..moveTo(x, 108)
        ..lineTo(x - 1, 122)
        ..cubicTo(x - 6, 126, x - 5, 128, x, 126)
        ..moveTo(x - 1, 122)
        ..cubicTo(x + 4, 126, x + 6, 127, x + 2, 124);
      canvas.drawPath(leg, feet);
    }

    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant RavenPerchedPainter oldDelegate) =>
      blink != oldDelegate.blink ||
      breath != oldDelegate.breath ||
      gaze != oldDelegate.gaze ||
      headTurn != oldDelegate.headTurn;
}

