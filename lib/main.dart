import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:screen_retriever/screen_retriever.dart';
import 'package:system_hotkeys/system_hotkeys.dart';
import 'package:window_manager/window_manager.dart';
import 'assistant_panel.dart';

final ValueNotifier<int> ravenPanelHotkeySignal = ValueNotifier<int>(0);
final ValueNotifier<String> ravenPanelHotkeyStatus = ValueNotifier<String>('جارٍ تسجيل الاختصار...');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();
  // Listen before registering so the first shortcut event cannot be missed.
  SystemHotkeys.events.listen((event) {
    if (event.id == 'toggle_raven_panel') {
      ravenPanelHotkeySignal.value++;
    }
  });

  // A previous registration may not exist (for example, on first launch).
  // Keep that cleanup failure separate so it never prevents registration.
  try {
    await SystemHotkeys.unregister('toggle_raven_panel');
  } catch (_) {}

  try {
    final hotkeyResult = await SystemHotkeys.register(
      'toggle_raven_panel',
      const HotKey(
        key: PhysicalKeyboardKey.keyV,
        modifiers: {HotKeyModifier.control, HotKeyModifier.alt},
      ),
    );
    ravenPanelHotkeyStatus.value = switch (hotkeyResult) {
      HotKeyResult.bound => 'اختصار Ctrl + Alt + V جاهز',
      HotKeyResult.conflict => 'الاختصار مستخدم من برنامج آخر؛ جرّب إغلاقه',
      HotKeyResult.unsupported => 'الاختصار غير مدعوم على هذا الجهاز',
      HotKeyResult.declined => 'لم يتم السماح بتسجيل الاختصار',
    };
  } catch (_) {
    ravenPanelHotkeyStatus.value = 'تعذر تسجيل الاختصار؛ يمكنك فتح الغراب بالضغط عليه';
  }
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
  bool _playing = false;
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
    ravenPanelHotkeySignal.addListener(_handleGlobalHotkey);
    _complete = _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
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

  void _handleGlobalHotkey() {
    if (!mounted) return;
    _togglePanel();
  }

  void _startWandering() {
    _wanderTimer?.cancel();
    if (!mounted || _panelOpen || !_moving) return;
    _wanderTimer = Timer.periodic(const Duration(milliseconds: 100), (_) => _wander());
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

  void _wander() {
    if (!mounted || _panelOpen || !_moving) return;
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
    // Move the compact transparent window itself, so the raven remains above
    // ordinary application windows instead of being confined to the desktop.
    windowManager.setPosition(_position);
  }

  Future<void> _loadSurahNames() async {
    try {
      final r = await http.get(Uri.parse('https://api.alquran.cloud/v1/surah'));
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
      final r = await http.get(Uri.parse('https://api.alquran.cloud/v1/surah/$n'));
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

  Future<void> _toggleAudio() async {
    try {
      if (_playing) {
        await _player.pause();
        if (mounted) setState(() => _playing = false);
      } else {
        await _player.play(UrlSource('https://cdn.islamic.network/quran/audio-surah/128/ar.alafasy/$_surah.mp3'));
        if (mounted) setState(() => _playing = true);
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
    final windowSize = opening ? const Size(370, 570) : const Size(330, 390);
    final nextPosition = _clampedPosition(_position, windowSize);

    if (opening) {
      _wanderTimer?.cancel();
      _wanderTimer = null;
      _wing.stop();
      _float.stop();
    }

    try {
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
    ravenPanelHotkeySignal.removeListener(_handleGlobalHotkey);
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
            windowManager.setPosition(_position);
          },
          onPanEnd: (_) {
            _startWandering();
          },
          child: AnimatedBuilder(
            animation: Listenable.merge([_wing, _float]),
            builder: (_, __) => CustomPaint(
              size: const Size(210, 210),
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
        onChanged: (v) { if (v != null) { _player.stop(); setState(() => _playing = false); _loadSurah(v); } },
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
          if (mounted) setState(() => _playing = false);
        }, icon: const Icon(Icons.stop_rounded)),
      ]),
      const SizedBox(height: 3),
      ValueListenableBuilder<String>(
        valueListenable: ravenPanelHotkeyStatus,
        builder: (_, status, __) => Text(
          status,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 9, color: muted),
        ),
      ),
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
    final c = Offset(size.width / 2, size.height / 2 + (bob - .5) * 7);
    final glow = Paint()..color = const Color(0x337E9BC5);
    canvas.drawCircle(c.translate(0, 8), 82, glow);
    final body = Paint()..color = const Color(0xFF05070D);
    final feather = Paint()..color = const Color(0xFF1B2637);
    canvas.drawOval(Rect.fromCenter(center: c.translate(-2, 32), width: 100, height: 125), body);
    canvas.drawOval(Rect.fromCenter(center: c.translate(-2, 13), width: 67, height: 88), feather);
    canvas.drawCircle(c.translate(9, -43), 43, body);
    final beak = Path()..moveTo(c.dx + 44, c.dy - 48)..lineTo(c.dx + 94, c.dy - 30)..lineTo(c.dx + 45, c.dy - 20)..close();
    canvas.drawPath(beak, Paint()..color = const Color(0xFF080B12));
    final wingPath = Path()..moveTo(c.dx - 48, c.dy + 5)
      ..quadraticBezierTo(c.dx - 8, c.dy - 35 - wing * 28, c.dx + 29, c.dy + 26)
      ..quadraticBezierTo(c.dx - 9, c.dy + 63, c.dx - 48, c.dy + 5)..close();
    canvas.drawPath(wingPath, Paint()..color = const Color(0xFF0B111D));
    canvas.drawCircle(c.translate(28, -48), 6, Paint()..color = const Color(0xFFEAF0FA));
    canvas.drawCircle(c.translate(30, -48), 3, Paint()..color = const Color(0xFF080D18));
    canvas.drawOval(Rect.fromCenter(center: c.translate(0, 96), width: 82, height: 11),
      Paint()..color = Colors.black.withOpacity(.25));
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
