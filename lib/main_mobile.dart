import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

void main() => runApp(const MidnightRavenMobileApp());

class MidnightRavenMobileApp extends StatelessWidget {
  const MidnightRavenMobileApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Midnight Raven',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF8FAFD8),
            brightness: Brightness.dark,
            surface: const Color(0xFF101827),
          ),
          scaffoldBackgroundColor: const Color(0xFF080D18),
          useMaterial3: true,
        ),
        home: const MobileHomePage(),
      );
}

class MobileHomePage extends StatefulWidget {
  const MobileHomePage({super.key});

  @override
  State<MobileHomePage> createState() => _MobileHomePageState();
}

class _MobileHomePageState extends State<MobileHomePage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wing = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 720),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _wing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Midnight Raven'),
          centerTitle: false,
          backgroundColor: Colors.transparent,
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Center(
                child: AnimatedBuilder(
                  animation: _wing,
                  builder: (context, _) => CustomPaint(
                    size: const Size(64, 64),
                    painter: _SmallRavenPainter(_wing.value),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'رفيقك الصغير',
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                'نسخة الهاتف بحجم بسيط ومن غير نافذة تغطي التطبيقات.',
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.6,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 22),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        textDirection: TextDirection.rtl,
                        children: [
                          Icon(Icons.sync_rounded, color: Color(0xFF9EB4D2)),
                          SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              'مزامنة الرسائل',
                              textDirection: TextDirection.rtl,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'غير مفعّلة بعد. يلزم إعداد اتصال آمن بين الهاتف والكمبيوتر قبل نقل أي رسالة.',
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          height: 1.6,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'لن يرسل التطبيق ردودًا تلقائية من غير مراجعتك.',
                        textDirection: TextDirection.rtl,
                        style:
                            TextStyle(fontSize: 12, color: Color(0xFF9EB4D2)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

class _SmallRavenPainter extends CustomPainter {
  const _SmallRavenPainter(this.wing);

  final double wing;

  @override
  void paint(Canvas canvas, Size size) {
    const unit = 2.8;
    final origin =
        Offset(size.width * .5 - 14.5 * unit, size.height * .5 - 14 * unit);
    const body = Color(0xFF18263A);
    const shadow = Color(0xFF0B121E);
    const blue = Color(0xFF29415E);
    final flap = math.sin(wing * math.pi) * .8;

    void cube(int x, int y, Color color) {
      final center = origin + Offset(x * unit, y * unit);
      final top = Path()
        ..moveTo(center.dx, center.dy - 2)
        ..lineTo(center.dx + 2.2, center.dy - .7)
        ..lineTo(center.dx, center.dy + .5)
        ..lineTo(center.dx - 2.2, center.dy - .7)
        ..close();
      final left = Path()
        ..moveTo(center.dx - 2.2, center.dy - .7)
        ..lineTo(center.dx, center.dy + .5)
        ..lineTo(center.dx, center.dy + 3)
        ..lineTo(center.dx - 2.2, center.dy + 1.8)
        ..close();
      final right = Path()
        ..moveTo(center.dx, center.dy + .5)
        ..lineTo(center.dx + 2.2, center.dy - .7)
        ..lineTo(center.dx + 2.2, center.dy + 1.8)
        ..lineTo(center.dx, center.dy + 3)
        ..close();
      canvas
        ..drawPath(left, Paint()..color = Color.lerp(color, Colors.black, .4)!)
        ..drawPath(
            right, Paint()..color = Color.lerp(color, Colors.black, .18)!)
        ..drawPath(top, Paint()..color = Color.lerp(color, Colors.white, .08)!);
    }

    // Tail and rear wing.
    for (var i = 0; i < 4; i++) {
      cube(8 - i, 16 + i, i.isEven ? shadow : body);
    }
    for (var x = -8; x < 0; x++) {
      final y = 10 + (flap * (x + 8) / 8).round();
      cube(14 + x, y, blue);
      if (x < -4) cube(14 + x, y + 1, shadow);
    }

    // Compact torso and square head.
    for (var y = 11; y <= 17; y++) {
      for (var x = 10; x <= 19; x++) {
        if (((x - 14.5) / 5) * ((x - 14.5) / 5) +
                ((y - 14) / 3.5) * ((y - 14) / 3.5) <=
            1) {
          cube(x, y, (x + y) % 4 == 0 ? blue : body);
        }
      }
    }
    for (var y = 7; y <= 11; y++) {
      for (var x = 17; x <= 21; x++) {
        cube(x, y, (x + y) % 3 == 0 ? blue : body);
      }
    }
    cube(22, 9, shadow);
    cube(23, 10, shadow);
    cube(20, 8, const Color(0xFFE8D39C));

    // Near wing follows the flap while staying within the small avatar.
    for (var x = -10; x <= 0; x++) {
      final y = 12 + (flap * (1 - (x + 10) / 12)).round();
      cube(14 + x, y, x.isEven ? shadow : blue);
      if (x < -5) cube(14 + x, y + 1, body);
    }
  }

  @override
  bool shouldRepaint(covariant _SmallRavenPainter oldDelegate) =>
      oldDelegate.wing != wing;
}
