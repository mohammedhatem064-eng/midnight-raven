import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';
import 'assistant_panel.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await windowManager.ensureInitialized();
    const options = WindowOptions(
      size: Size(330, 390),
      center: true,
      backgroundColor: Colors.transparent,
      skipTaskbar: true,
      titleBarStyle: TitleBarStyle.hidden,
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.setAsFrameless();
      await windowManager.setBackgroundColor(Colors.transparent);
      await windowManager.setAlwaysOnTop(true);
      await windowManager.setSkipTaskbar(true);
      await windowManager.show();
    });
  } catch (_) {
    try {
      await windowManager.show();
    } catch (_) {}
  }
  runApp(const MidnightRavenApp());
}

const ink = Color(0xFF080D18);
const silver = Color(0xFFE7ECF5);
const muted = Color(0xFF9AA8BD);
const accent = Color(0xFF9EB4D2);

class MidnightRavenApp extends StatelessWidget {
  const MidnightRavenApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Midnight Raven',
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(useMaterial3: true).copyWith(
      scaffoldBackgroundColor: Colors.transparent,
      colorScheme: const ColorScheme.dark(primary: accent, surface: Color(0xF0111A2B)),
      textTheme: ThemeData.dark().textTheme.apply(bodyColor: silver, displayColor: silver),
    ),
    home: const RavenPet(),
  );
}

class RavenPet extends StatefulWidget {
  const RavenPet({super.key});
  @override
  State<RavenPet> createState() => _RavenPetState();
}

class _RavenPetState extends State<RavenPet> with TickerProviderStateMixin {
  late final AnimationController _wing = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true);
  late final AnimationController _float = AnimationController(
    vsync: this, duration: const Duration(seconds: 5))..repeat(reverse: true);
  final AudioPlayer _player = AudioPlayer();
  Timer? _wanderTimer;
  Offset _position = const Offset(80, 120);
  Offset _direction = const Offset(1, .35);
  Size _screen = const Size(1280, 800);
  bool _panelOpen = false;
  bool _panelTransition = false;
  bool _quranLoaded = false;
  bool _assistantMode = false;
  bool _moving = true;
  bool _loading = false;
  bool _windowMoveInProgress = false;
  bool _playing = false;
  bool _audioPaused = false;
  int _surah = 1;
  int _request = 0;
  String? _error;
  List<String> _surahNames = [];
  List<String> _verses = [];
  StreamSubscription<void>? _complete;

  @override
  void initState() {
    super.initState();
    _initializeRoaming();
    _complete = _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() { _playing = false; _audioPaused = false; });
    });
  }

  Offset _clampedPosition(Offset position, Size windowSize) {
    final maxX = math.max(0.0, _screen.width - windowSize.width).toDouble();
    final maxY = math.max(0.0, _screen.height - windowSize.height).toDouble();
    return Offset(
      position.dx.clamp(0.0, maxX).toDouble(),
      position.dy.clamp(0.0, maxY).toDouble(),
    );
  }

  Future<void> _initializeRoaming() async {
    try {
      final display = await screenRetriever.getPrimaryDisplay();
      final s = display.size;
      _screen = Size(s.width, s.height);
      // The window may have been opened while display information was loading.
      if (mounted && !_panelOpen) {
        _position = _clampedPosition(
          Offset(math.max(12, s.width - 390), math.max(40, s.height * .55)),
          const Size(330, 390),
        );
        await windowManager.setPosition(_position);
      }
    } catch (_) {
      _screen = const Size(1280, 800);
    }
    if (!_panelOpen && _moving) _startWandering();
  }

  void _startWandering() {
    _wanderTimer?.cancel();
    if (!mounted || _panelOpen || !_moving) return;
    _wanderTimer = Timer.periodic(const Duration(milliseconds: 100), (_) { unawaited(_wander()); });
  }

  void _toggleMovement() {
    setState(() => _moving = !_moving);
    if (_moving) {
      _startWandering();
    } else {
      _wanderTimer?.cancel();
      _wanderTimer = null;
    }
  }

  Future<void> _wander() async {
    if (!mounted || _panelOpen || _panelTransition || !_moving || _windowMoveInProgress) return;
    final maxX = math.max(0.0, _screen.width - 340).toDouble();
    final maxY = math.max(0.0, _screen.height - 400).toDouble();
    var next = _position + _direction * 2.0;
    if (next.dx < 0 || next.dx > maxX) {
      _direction = Offset(-_direction.dx, _direction.dy);
      next = Offset(next.dx.clamp(0.0, maxX).toDouble(), next.dy);
    }
    if (next.dy < 0 || next.dy > maxY) {
      _direction = Offset(_direction.dx, -_direction.dy);
      next = Offset(next.dx, next.dy.clamp(0.0, maxY).toDouble());
    }
    _position = next;
    _windowMoveInProgress = true;
    try {
      await windowManager.setPosition(_position);
    } catch (_) {
      // Ignore transient native window errors instead of stopping the app.
    } finally {
      _windowMoveInProgress = false;
    }
  }

  Future<void> _loadSurahNames() async {
    try {
      final r = await http.get(
        Uri.parse('https://api.alquran.cloud/v1/surah'),
      ).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return;
      final data = (jsonDecode(r.body) as Map<String, dynamic>)['data'] as List;
      if (!mounted) return;
      setState(() => _surahNames = data.map((e) => (e as Map<String, dynamic>)['name'] as String? ?? '').toList());
    } catch (_) {}
  }

  Future<void> _loadSurah(int n) async {
    final id = ++_request;
    setState(() { _loading = true; _error = null; _verses = []; _surah = n; });
    try {
      final r = await http.get(
        Uri.parse('https://api.alquran.cloud/v1/surah/$n'),
      ).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) throw Exception();
      final d = (jsonDecode(r.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      if (!mounted || id != _request) return;
      setState(() {
        _verses = (d['ayahs'] as List).map((a) => (a as Map<String, dynamic>)['text'] as String).toList();
        _loading = false;
      });
    } catch (_) {
      if (mounted && id == _request) setState(() { _loading = false; _error = 'تعذر تحميل القرآن. تحقق من الإنترنت.'; });
    }
  }

  Future<void> _changeSurah(int surah) async {
    try { await _player.stop(); } catch (_) {}
    if (!mounted) return;
    setState(() { _playing = false; _audioPaused = false; });
    await _loadSurah(surah);
  }

  Future<void> _toggleAudio() async {
    try {
      if (_playing) {
        await _player.pause();
        if (mounted) setState(() { _playing = false; _audioPaused = true; });
      } else if (_audioPaused) {
        await _player.resume();
        if (mounted) setState(() { _playing = true; _audioPaused = false; });
      } else {
        await _player.play(UrlSource('https://cdn.islamic.network/quran/audio-surah/128/ar.alafasy/$_surah.mp3'));
        if (mounted) setState(() { _playing = true; _audioPaused = false; });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر تشغيل التلاوة. حاول مرة أخرى.');
    }
  }

  Future<void> _togglePanel() async {
    if (_panelTransition || !mounted) return;
    _panelTransition = true;
    final wasOpen = _panelOpen;
    final opening = !wasOpen;
    final oldPosition = _position;
    _wanderTimer?.cancel();
    _wanderTimer = null;
    final windowSize = opening ? const Size(370, 570) : const Size(330, 390);
    final nextPosition = _clampedPosition(_position, windowSize);

    if (opening) {
      _wanderTimer?.cancel();
      _wanderTimer = null;
      _wing.stop();
      _float.stop();
    }

    try {
      while (_windowMoveInProgress) {
        await Future<void>.delayed(const Duration(milliseconds: 12));
      }
      await windowManager.setSize(windowSize);
      await windowManager.setPosition(nextPosition);
      if (!mounted) return;

      _position = nextPosition;
      setState(() {
        _panelOpen = opening;
        if (!opening) _assistantMode = false;
      });

      if (opening && !_quranLoaded) {
        _quranLoaded = true;
        _loadSurahNames();
        _loadSurah(_surah);
      } else if (!opening) {
        _wing.repeat(reverse: true);
        _float.repeat(reverse: true);
        _startWandering();
      }
    } catch (_) {
      // Keep the UI and native window in the same state if resizing fails.
      _position = oldPosition;
      try {
        await windowManager.setSize(
          wasOpen ? const Size(370, 570) : const Size(330, 390),
        );
        await windowManager.setPosition(oldPosition);
      } catch (_) {}
      if (!wasOpen && mounted) {
        _wing.repeat(reverse: true);
        _float.repeat(reverse: true);
        _startWandering();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تغيير حجم لوحة الغراب. حاول مرة أخرى.')),
        );
      }
    } finally {
      _panelTransition = false;
    }
  }

  @override
  void dispose() {
    _wanderTimer?.cancel();
    _complete?.cancel();
    _player.dispose();
    _wing.dispose();
    _float.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    body: Stack(children: [
      if (!_panelOpen)
        Center(child: GestureDetector(
          onTap: _togglePanel,
          onPanUpdate: (d) {
            _wanderTimer?.cancel();
            _position = _clampedPosition(
              _position + d.delta,
              const Size(330, 390),
            );
            windowManager.setPosition(_position).catchError((_) {});
          },
          onPanEnd: (_) {
            _startWandering();
          },
          child: AnimatedBuilder(
            animation: Listenable.merge([_wing, _float]),
            builder: (_, __) => CustomPaint(
              size: const Size(280, 280),
              painter: RavenPetPainter(wing: _wing.value, bob: _float.value),
            ),
          ),
        ))
      else
        _servicePanel(),
    ]),
  );

  Widget _servicePanel() => Container(
    margin: const EdgeInsets.all(8),
    padding: const EdgeInsets.all(17),
    decoration: BoxDecoration(
      color: const Color(0xF20B1220),
      borderRadius: BorderRadius.circular(25),
      border: Border.all(color: const Color(0x557F96B8)),
      boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 24, spreadRadius: 2)],
    ),
    child: _assistantMode ? AssistantPanel(
      onBack: () => setState(() => _assistantMode = false),
      onClose: _togglePanel,
    ) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const CustomPaint(size: Size(34, 34), painter: RavenHeadPainter()),
        const SizedBox(width: 10),
        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('MIDNIGHT RAVEN', style: TextStyle(fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.bold)),
          Text('رفيقك الصغير على سطح المكتب', style: TextStyle(fontSize: 10, color: muted)),
        ])),
        IconButton(tooltip: 'المساعد الصوتي', onPressed: () => setState(() => _assistantMode = !_assistantMode), icon: const Icon(Icons.record_voice_over_rounded, size: 19)),
        IconButton(tooltip: 'إغلاق', onPressed: _togglePanel, icon: const Icon(Icons.close, size: 19)),
      ]),
      const SizedBox(height: 10),
      const Text('أهلًا، أنا الغراب بتاعك 🖤', textDirection: TextDirection.rtl,
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
      const SizedBox(height: 5),
      const Text('أقدر أفتح لك القرآن الكريم وأكون رفيق هادي على شاشتك.',
        textDirection: TextDirection.rtl, style: TextStyle(fontSize: 11, color: muted)),
      const SizedBox(height: 14),
      Row(children: [
        const Icon(Icons.menu_book_rounded, color: accent, size: 17),
        const SizedBox(width: 7),
        const Expanded(child: Text('القرآن الكريم', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
        if (_loading) const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.5)),
      ]),
      const SizedBox(height: 7),
      DropdownButtonFormField<int>(
        value: _surah, dropdownColor: const Color(0xFF172238),
        decoration: InputDecoration(
          filled: true, fillColor: Colors.white.withOpacity(.055),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        ),
        items: List.generate(114, (i) => DropdownMenuItem(value: i + 1,
          child: Text(_surahNames.length > i ? _surahNames[i] : 'سورة رقم ${i + 1}', style: const TextStyle(fontSize: 12)))),
        onChanged: (v) { if (v != null) unawaited(_changeSurah(v)); },
      ),
      const SizedBox(height: 9),
      Expanded(child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white.withOpacity(.045), borderRadius: BorderRadius.circular(14)),
        child: _error != null
          ? Center(child: Text(_error!, textDirection: TextDirection.rtl, style: const TextStyle(color: muted, fontSize: 11)))
          : _verses.isEmpty
            ? const Center(child: Text('جاري تحميل السورة...', style: TextStyle(color: muted, fontSize: 11)))
            : SingleChildScrollView(child: Text(_verses.join(' ۞ '), textDirection: TextDirection.rtl,
                textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'Georgia', fontSize: 15, height: 2, color: silver))),
      )),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: FilledButton.icon(
          onPressed: _toggleAudio,
          icon: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
          label: Text(_playing ? 'إيقاف مؤقت' : 'تشغيل التلاوة'),
        )),
        const SizedBox(width: 8),
        IconButton.filledTonal(onPressed: () async {
          await _player.stop();
          if (mounted) setState(() { _playing = false; _audioPaused = false; });
        }, icon: const Icon(Icons.stop_rounded)),
      ]),
      const SizedBox(height: 3),
      const Text('الغراب بيتحرك بهدوء فوق نوافذ سطح المكتب.',
        textAlign: TextAlign.center, style: TextStyle(fontSize: 9, color: muted)),
      Row(children: [
        const Icon(Icons.open_with, size: 13, color: muted),
        const SizedBox(width: 5),
        const Expanded(child: Text('اسحب الغراب لتحريكه • اضغط عليه لفتح اللوحة', style: TextStyle(fontSize: 9, color: muted))),
        TextButton(onPressed: _toggleMovement,
          child: Text(_moving ? 'إيقاف الحركة' : 'تشغيل الحركة', style: const TextStyle(fontSize: 10))),
      ]),
    ]),
  );
}

class RavenPetPainter extends CustomPainter {
  RavenPetPainter({required this.wing, required this.bob});
  final double wing;
  final double bob;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width * .5, size.height * .49 + (bob - .5) * 5);
    final body = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF344052), Color(0xFF111722), Color(0xFF030509)],
      ).createShader(Rect.fromCenter(center: c, width: 120, height: 150));
    final dark = Paint()..color = const Color(0xFF080D15);
    final glint = Paint()
      ..color = const Color(0xFF8FAFD8).withOpacity(.58)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round;

    // A soft, layered blue-black glow gives the bird depth without a flat badge.
    final auraBounds = Rect.fromCenter(
      center: c.translate(0, 5),
      width: 236,
      height: 236,
    );
    final aura = Paint()
      ..shader = const RadialGradient(
        colors: [
          Color(0x3B7899C8),
          Color(0x247895C0),
          Color(0x0D7895C0),
          Colors.transparent,
        ],
        stops: [0, .42, .72, 1],
      ).createShader(auraBounds);
    canvas.drawOval(auraBounds, aura);
    canvas.drawOval(Rect.fromCenter(center: c.translate(0, 87), width: 96, height: 11),
      Paint()..color = Colors.black.withOpacity(.28));

    // Individually shaped tail feathers.
    for (var i = -2; i <= 2; i++) {
      final x = i * 8.0;
      final tail = Path()
        ..moveTo(c.dx - 18 + x * .2, c.dy + 38)
        ..quadraticBezierTo(c.dx - 17 + x, c.dy + 75, c.dx + x * 1.5, c.dy + 101)
        ..quadraticBezierTo(c.dx + 7 + x, c.dy + 70, c.dx + 13 + x * .3, c.dy + 39)
        ..close();
      canvas.drawPath(tail, i.isEven ? dark : body);
      canvas.drawPath(tail, glint);
    }

    // Breast and layered plumage.
    canvas.drawOval(Rect.fromCenter(center: c.translate(-2, 24), width: 73, height: 106), body);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-.12);
    canvas.drawOval(Rect.fromCenter(center: const Offset(-2, 23), width: 51, height: 77), dark);
    for (var row = 0; row < 5; row++) {
      for (var col = -2; col <= 2; col++) {
        final f = Path()
          ..moveTo(col * 7.0 - 8, row * 12.0 + 1)
          ..quadraticBezierTo(col * 7.0, row * 12.0 + 7, col * 7.0 + 5, row * 12.0 + 14)
          ..quadraticBezierTo(col * 7.0 - 2, row * 12.0 + 10, col * 7.0 - 8, row * 12.0 + 1)
          ..close();
        canvas.drawPath(f, Paint()..color = const Color(0xFF172131).withOpacity(.68));
      }
    }
    canvas.restore();

    // Wing articulation and separated primary feathers.
    final flap = (wing * 2 - 1) * .62;
    canvas.save();
    canvas.translate(c.dx - 25, c.dy + 3);
    canvas.rotate(-.18 - flap);
    final wingShape = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(-28, -28, -81, -61)
      ..quadraticBezierTo(-73, -15, -58, 18)
      ..quadraticBezierTo(-39, 43, -4, 39)
      ..close();
    canvas.drawPath(wingShape, dark);
    for (var i = 0; i < 7; i++) {
      final d = i * 8.0;
      final feather = Path()
        ..moveTo(-7 - d * .48, 8 + d * .12)
        ..quadraticBezierTo(-28 - d, -10 - d * .55, -42 - d * 1.15, -38 - d * .9)
        ..quadraticBezierTo(-35 - d * .65, -5 + d * .6, -7 - d * .48, 8 + d * .12)
        ..close();
      canvas.drawPath(feather, Paint()..color = i.isEven ? const Color(0xFF1A2638) : const Color(0xFF0D1420));
      canvas.drawPath(feather, glint);
    }
    canvas.restore();

    // Far wing edge.
    final farWing = Path()
      ..moveTo(c.dx + 2, c.dy + 4)
      ..quadraticBezierTo(c.dx + 39, c.dy - 30 + flap * 9, c.dx + 72, c.dy - 48 + flap * 13)
      ..quadraticBezierTo(c.dx + 60, c.dy + 4, c.dx + 30, c.dy + 39)
      ..close();
    canvas.drawPath(farWing, Paint()..color = const Color(0xFF101927));
    canvas.drawPath(farWing, glint);

    // Head, hooked beak and reflective eye.
    final head = c.translate(17, -43);
    canvas.drawCircle(head, 28, body);
    final beak = Path()
      ..moveTo(head.dx + 20, head.dy - 7)
      ..quadraticBezierTo(head.dx + 43, head.dy - 2, head.dx + 54, head.dy + 3)
      ..quadraticBezierTo(head.dx + 43, head.dy + 10, head.dx + 24, head.dy + 11)
      ..quadraticBezierTo(head.dx + 31, head.dy + 16, head.dx + 25, head.dy + 19)
      ..quadraticBezierTo(head.dx + 29, head.dy + 8, head.dx + 20, head.dy - 7)
      ..close();
    canvas.drawPath(beak, Paint()..color = const Color(0xFF030509));
    canvas.drawCircle(head.translate(14, -7), 4.2, Paint()..color = const Color(0xFFE5D7B5));
    canvas.drawCircle(head.translate(15, -7), 2.2, Paint()..color = const Color(0xFF05070B));
    canvas.drawCircle(head.translate(15.8, -7.8), .8, Paint()..color = Colors.white);

    // Feet remain tucked during flight.
    final feet = Paint()..color = const Color(0xFF242B36)..strokeWidth = 2.4..strokeCap = StrokeCap.round;
    for (var i = 0; i < 2; i++) {
      final x = c.dx - 10 + i * 17;
      canvas.drawLine(Offset(x, c.dy + 65), Offset(x + 5, c.dy + 73), feet);
      canvas.drawLine(Offset(x + 5, c.dy + 73), Offset(x + 12, c.dy + 70), feet);
    }
  }

  @override
  bool shouldRepaint(covariant RavenPetPainter old) => old.wing != wing || old.bob != bob;
}

class RavenHeadPainter extends CustomPainter {
  const RavenHeadPainter();
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = const Color(0xFF080D18);
    canvas.drawCircle(Offset(s.width / 2, s.height / 2), s.width / 2, Paint()..color = const Color(0xFF29384F));
    canvas.drawOval(Rect.fromCenter(center: Offset(s.width * .45, s.height * .55), width: 20, height: 23), p);
    canvas.drawCircle(Offset(s.width * .55, s.height * .32), 9, p);
    final beak = Path()..moveTo(s.width * .69, s.height * .3)..lineTo(s.width * .98, s.height * .43)..lineTo(s.width * .68, s.height * .5)..close();
    canvas.drawPath(beak, Paint()..color = const Color(0xFF05070D));
    canvas.drawCircle(Offset(s.width * .6, s.height * .3), 1.8, Paint()..color = silver);
  }
  @override
  bool shouldRepaint(covariant RavenHeadPainter old) => false;
}
