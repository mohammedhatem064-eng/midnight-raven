import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show AllocatorAlloc, NativeType, Pointer, StructPointer;
import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:ffi/ffi.dart';
import 'package:material_ui/material_ui.dart';
import 'package:midnight_raven/raven_art.dart';
import 'package:http/http.dart' as http;
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';
import 'package:win32/win32.dart';
import 'assistant_panel.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await windowManager.ensureInitialized();
    const options = WindowOptions(
      title: 'Nemo',
      size: _petWindowSize,
      center: true,
      backgroundColor: Colors.transparent,
      skipTaskbar: false,
      titleBarStyle: TitleBarStyle.hidden,
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.setAsFrameless();
      await windowManager.setBackgroundColor(Colors.transparent);
      await windowManager.setAlwaysOnTop(true);
      await windowManager.setSkipTaskbar(false);
      await windowManager.show();
    });
  } catch (_) {
    try {
      await windowManager.setSkipTaskbar(false);
      await windowManager.show();
    } catch (_) {}
  }
  runApp(const MidnightRavenApp());
}

const ink = Color(0xFF080808);
const silver = Color(0xFFE7E7E7);
const muted = Color(0xFFA5A5A5);
const accent = Color(0xFFE2E2E2);
const Size _petWindowSize = Size(180, 190);
const double _ravenFootOffsetY = 139;
const double _ravenBodyOffsetX = 108;

final List<Rect> _enumeratedWindowBounds = <Rect>[];
double _desktopScaleFactor = 1.0;

@pragma('vm:entry-point')
int _collectVisibleWindow(Pointer<NativeType> hwnd, int lParam) {
  try {
    final windowHandle = HWND(hwnd);
    if (!IsWindowVisible(windowHandle) || IsIconic(windowHandle)) return 1;
    if (GetWindowTextLength(windowHandle).value <= 0) return 1;
    final rectPointer = calloc<RECT>();
    try {
      if (!GetWindowRect(windowHandle, rectPointer).value) return 1;
      final rect = Rect.fromLTRB(
        rectPointer.ref.left / _desktopScaleFactor,
        rectPointer.ref.top / _desktopScaleFactor,
        rectPointer.ref.right / _desktopScaleFactor,
        rectPointer.ref.bottom / _desktopScaleFactor,
      );
      if (rect.width >= 280 && rect.height >= 180) {
        _enumeratedWindowBounds.add(rect);
      }
    } finally {
      calloc.free(rectPointer);
    }
  } catch (_) {
    // A window may disappear while the desktop is being scanned.
  }
  return 1;
}

List<Rect> _visibleApplicationBounds() {
  _enumeratedWindowBounds.clear();
  try {
    EnumWindows(
      Pointer.fromFunction<WNDENUMPROC>(_collectVisibleWindow, 0),
      LPARAM(0),
    );
  } catch (_) {}
  return List<Rect>.unmodifiable(_enumeratedWindowBounds);
}

class MidnightRavenApp extends StatelessWidget {
  const MidnightRavenApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Midnight Raven',
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(useMaterial3: true).copyWith(
          scaffoldBackgroundColor: Colors.transparent,
          colorScheme: const ColorScheme.dark(
              primary: accent, surface: Color(0xF0131313)),
          textTheme: ThemeData.dark()
              .textTheme
              .apply(bodyColor: silver, displayColor: silver),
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
  late final AnimationController _idle = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );
  late final AnimationController _wing = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200));
  late final AnimationController _float =
      AnimationController(vsync: this, duration: const Duration(seconds: 5));
  final AudioPlayer _player = AudioPlayer();
  Timer? _wanderTimer;
  Offset _position = const Offset(80, 120);
  Offset? _destination;
  final math.Random _random = math.Random();
  int _restTicks = 0;
  Size _screen = const Size(1280, 800);
  bool _panelOpen = false;
  bool _panelTransition = false;
  bool _quranLoaded = false;
  bool _surahNamesFailed = false;
  bool _assistantMode = false;
  bool _moving = false;
  bool _loading = false;
  bool _windowMoveInProgress = false;
  bool _playing = false;
  bool _audioPaused = false;
  bool _focusMode = false;
  Timer? _focusTimer;
  Timer? _clockTimer;
  DateTime _now = DateTime.now();
  int _surah = 1;
  int _request = 0;
  String? _error;
  List<String> _surahNames = [];
  List<String> _verses = [];
  StreamSubscription<void>? _complete;

  @override
  void initState() {
    super.initState();
    _idle.repeat();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) { if (mounted) setState(() => _now = DateTime.now()); });
    _initializeRoaming();
    _complete = _player.onPlayerComplete.listen((_) {
      if (mounted)
        setState(() {
          _playing = false;
          _audioPaused = false;
        });
    });
  }

  double _blinkAmount(double t) {
    double pulse(double center) {
      final distance = (t - center).abs();
      final circularDistance = math.min(distance, 1 - distance);
      return (1 - circularDistance / .012).clamp(0.0, 1.0).toDouble();
    }

    return math.max(pulse(.08), pulse(.58));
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
      final scaleFactor = display.scaleFactor?.toDouble() ?? 1.0;
      _desktopScaleFactor = scaleFactor > 0 ? scaleFactor : 1.0;
      _screen = Size(s.width, s.height);
      // The window may have been opened while display information was loading.
      if (mounted && !_panelOpen) {
        _position = _clampedPosition(
          Offset(math.max(12, s.width - _petWindowSize.width - 24),
              math.max(24, s.height * .42)),
          _petWindowSize,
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
    _wanderTimer = Timer.periodic(const Duration(milliseconds: 55), (_) {
      unawaited(_wander());
    });
  }

  void _setMovement(bool moving) {
    // This version stays perched; the assistant no longer starts roaming or flight.
    if (moving) return;
    if (!mounted || _moving == moving) return;
    setState(() => _moving = moving);
    _destination = null;
    _restTicks = 0;
    if (_moving) {
      if (!_panelOpen) {
        if (!_wing.isAnimating) _wing.repeat(reverse: true);
        if (!_float.isAnimating) _float.repeat(reverse: true);
        _startWandering();
      }
    } else {
      _wanderTimer?.cancel();
      _wanderTimer = null;
      _wing.stop();
      _float.stop();
    }
  }

  Offset _choosePerchPosition() {
    final bounds = _visibleApplicationBounds().where((rect) {
      final coversDesktop = rect.width >= _screen.width * .97 &&
          rect.height >= _screen.height * .97;
      return !coversDesktop &&
          rect.right > 0 &&
          rect.left < _screen.width &&
          rect.bottom > 0 &&
          rect.top < _screen.height;
    }).toList();

    final maxX = math.max(0.0, _screen.width - _petWindowSize.width).toDouble();
    final maxY =
        math.max(0.0, _screen.height - _petWindowSize.height).toDouble();
    if (bounds.isNotEmpty) {
      final rect = bounds[_random.nextInt(bounds.length)];
      final usableWidth = math.max(0.0, rect.width - 110).toDouble();
      final perchX = rect.left + 55 + _random.nextDouble() * usableWidth;
      final x = (perchX - _ravenBodyOffsetX).clamp(0.0, maxX).toDouble();
      final y = (rect.top - _ravenFootOffsetY)
          .clamp(-_ravenFootOffsetY, maxY)
          .toDouble();
      return Offset(x, y);
    }

    // If no app windows are open, rest on a screen edge.
    switch (_random.nextInt(3)) {
      case 0:
        return Offset(0, _random.nextDouble() * maxY);
      case 1:
        return Offset(maxX, _random.nextDouble() * maxY);
      default:
        return Offset(_random.nextDouble() * maxX, maxY);
    }
  }

  Future<void> _moveTo(Offset next) async {
    _position = next;
    _windowMoveInProgress = true;
    try {
      await windowManager.setPosition(next);
    } catch (_) {
      // Ignore transient native window errors instead of stopping the app.
    } finally {
      _windowMoveInProgress = false;
    }
  }

  Future<void> _wander() async {
    if (!mounted ||
        _panelOpen ||
        _panelTransition ||
        !_moving ||
        _windowMoveInProgress) return;
    if (_restTicks > 0) {
      _restTicks--;
      return;
    }

    _destination ??= _choosePerchPosition();
    final delta = _destination! - _position;
    if (delta.distance < 4) {
      final landing = _destination!;
      _destination = null;
      _restTicks = 55 + _random.nextInt(55);
      _wing.stop();
      _float.stop();
      await _moveTo(landing);
      return;
    }

    if (!_wing.isAnimating) _wing.repeat(reverse: true);
    if (!_float.isAnimating) _float.repeat(reverse: true);
    final travel = math.min(5.5, delta.distance).toDouble();
    await _moveTo(_position + delta / delta.distance * travel);
  }

  Future<void> _loadSurahNames() async {
    try {
      final r = await http
          .get(
            Uri.parse('https://api.alquran.cloud/v1/surah'),
          )
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) throw Exception('Could not load surah names');
      final data = (jsonDecode(r.body) as Map<String, dynamic>)['data'] as List;
      if (!mounted) return;
      setState(() {
        _surahNames = data
            .map((e) => (e as Map<String, dynamic>)['name'] as String? ?? '')
            .toList();
        _surahNamesFailed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _surahNamesFailed = true);
    }
  }

  Future<void> _loadSurah(int n) async {
    final id = ++_request;
    setState(() {
      _loading = true;
      _error = null;
      _verses = [];
      _surah = n;
    });
    try {
      final r = await http
          .get(
            Uri.parse('https://api.alquran.cloud/v1/surah/$n'),
          )
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) throw Exception();
      final d = (jsonDecode(r.body) as Map<String, dynamic>)['data']
          as Map<String, dynamic>;
      if (!mounted || id != _request) return;
      setState(() {
        _verses = (d['ayahs'] as List)
            .map((a) => (a as Map<String, dynamic>)['text'] as String)
            .toList();
        _loading = false;
      });
    } catch (_) {
      if (mounted && id == _request)
        setState(() {
          _loading = false;
          _error = 'تعذر تحميل القرآن. تحقق من الإنترنت.';
        });
    }
  }

  Future<void> _changeSurah(int surah) async {
    try {
      await _player.stop();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _playing = false;
      _audioPaused = false;
    });
    await _loadSurah(surah);
  }

  Future<void> _toggleAudio() async {
    try {
      if (_playing) {
        await _player.pause();
        if (mounted)
          setState(() {
            _playing = false;
            _audioPaused = true;
          });
      } else if (_audioPaused) {
        await _player.resume();
        if (mounted)
          setState(() {
            _playing = true;
            _audioPaused = false;
          });
      } else {
        await _player.play(UrlSource(
            'https://cdn.islamic.network/quran/audio-surah/128/ar.alafasy/$_surah.mp3'));
        if (mounted)
          setState(() {
            _playing = true;
            _audioPaused = false;
          });
      }
    } catch (_) {
      if (mounted)
        setState(() => _error = 'تعذر تشغيل التلاوة. حاول مرة أخرى.');
    }
  }

  void _startFocus(int minutes) {
    _focusTimer?.cancel();
    setState(() { _focusMode = true; _assistantMode = false; });
    _focusTimer = Timer(Duration(minutes: minutes), () { if (mounted) setState(() => _focusMode = false); });
  }

  Future<void> _togglePanel() async {
    if (_panelTransition || !mounted) return;
    _panelTransition = true;
    final wasOpen = _panelOpen;
    final opening = !wasOpen;
    final oldPosition = _position;
    _wanderTimer?.cancel();
    _wanderTimer = null;
    final windowSize = opening ? const Size(370, 570) : _petWindowSize;
    final nextPosition = _clampedPosition(_position, windowSize);

    if (opening) {
      _wanderTimer?.cancel();
      _wanderTimer = null;
      _wing.stop();
      _float.stop();
      _idle.stop();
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
      if (!opening) _idle.repeat();

      if (opening && !_quranLoaded) {
        _quranLoaded = true;
        _loadSurahNames();
        _loadSurah(_surah);
      } else if (!opening && _moving) {
        _wing.repeat(reverse: true);
        _float.repeat(reverse: true);
        _startWandering();
      }
    } catch (_) {
      // Keep the UI and native window in the same state if resizing fails.
      _position = oldPosition;
      try {
        await windowManager.setSize(
          wasOpen ? const Size(370, 570) : _petWindowSize,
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
          const SnackBar(
              content: Text('تعذر تغيير حجم لوحة الغراب. حاول مرة أخرى.')),
        );
      }
    } finally {
      _panelTransition = false;
    }
  }

  @override
  void dispose() {
    _wanderTimer?.cancel();
    _focusTimer?.cancel();
    _clockTimer?.cancel();
    _complete?.cancel();
    _player.dispose();
    _wing.dispose();
    _float.dispose();
    _idle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(children: [
          if (!_panelOpen)
            Center(
                child: GestureDetector(
              onTap: _togglePanel,
              onPanUpdate: (d) {
                _wanderTimer?.cancel();
                _position = _clampedPosition(
                  _position + d.delta,
                  _petWindowSize,
                );
                windowManager.setPosition(_position).catchError((_) {});
              },
              onPanEnd: (_) {
                _startWandering();
              },
              child: Transform.scale(
                scale: .48,
                child: AnimatedBuilder(
                  animation: _idle,
                  builder: (context, child) {
                    final t = _idle.value;
                    return Transform.translate(
                      offset: Offset(0, math.sin(t * math.pi * 2) * 2.5),
                      child: const CustomPaint(
                        size: Size(180, 120),
                        painter: NemoPainter(),
                      ),
                    );
                  },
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
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xF2252525), Color(0xF2141414), Color(0xF2090909)],
          ),
          borderRadius: BorderRadius.circular(25),
          border: Border.all(color: const Color(0x557F96B8)),
          boxShadow: const [
            BoxShadow(color: Colors.black54, blurRadius: 24, spreadRadius: 2)
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned(
                top: -74,
                right: -64,
                child: IgnorePointer(
                  child: Container(
                    width: 190,
                    height: 190,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [Color(0x665B5B5B), Color(0x00333333)],
                      ),
                    ),
                  ),
                ),
              ),
              _assistantMode
                  ? AssistantPanel(
                      onMovementChanged: _setMovement,
                      onBack: () => setState(() => _assistantMode = false),
                      onClose: _togglePanel,
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                          Row(children: [
                            const CustomPaint(
                                size: Size(34, 34),
                                painter: NemoPainter()),
                            const SizedBox(width: 10),
                            const Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text('NEMO',
                                      style: TextStyle(
                                          fontSize: 11,
                                          letterSpacing: 2,
                                          fontWeight: FontWeight.bold)),
                                  Text('رفيقك الصغير على سطح المكتب',
                                      style: TextStyle(
                                          fontSize: 10, color: muted)),
                                ])),
                            IconButton(
                                tooltip: 'المساعد الصوتي',
                                onPressed: () => setState(
                                    () => _assistantMode = !_assistantMode),
                                icon: const Icon(
                                    Icons.record_voice_over_rounded,
                                    size: 19)),
                            IconButton(
                                tooltip: 'إغلاق',
                                onPressed: _togglePanel,
                                icon: const Icon(Icons.close, size: 19)),
                          ]),
                          const SizedBox(height: 10),
                          const Text('أهلًا، أنا Nemo 🐠',
                              textDirection: TextDirection.rtl,
                              style: TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 5),
                          const Text(
                              'أقدر أفتح لك القرآن الكريم وأكون رفيق هادي على شاشتك.',
                              textDirection: TextDirection.rtl,
                              style: TextStyle(fontSize: 11, color: muted)),
                          Text('${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}  •  Nemo جاهز', textDirection: TextDirection.rtl, style: const TextStyle(color: muted)),
                          Wrap(alignment: WrapAlignment.end, spacing: 6, children: [for (final m in [15, 25, 50]) OutlinedButton(onPressed: _focusMode ? null : () => _startFocus(m), child: Text('تركيز $m د')), if (_focusMode) TextButton(onPressed: () { _focusTimer?.cancel(); setState(() => _focusMode = false); }, child: const Text('إنهاء'))]),
                          const Text('وضع التركيز يوقف أوامر Nemo فقط ولا يغلق برامج ويندوز.', textDirection: TextDirection.rtl, style: TextStyle(fontSize: 10, color: muted)),
                          const SizedBox(height: 14),
                          Row(children: [
                            const Icon(Icons.menu_book_rounded,
                                color: accent, size: 17),
                            const SizedBox(width: 7),
                            const Expanded(
                                child: Text('القرآن الكريم',
                                    style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600))),
                            if (_loading)
                              const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 1.5)),
                          ]),
                          const SizedBox(height: 7),
                          DropdownButtonFormField<int>(
                            initialValue: _surah,
                            dropdownColor: const Color(0xFF172238),
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: Colors.white.withValues(alpha: .055),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 3),
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide.none),
                            ),
                            items: List.generate(
                                114,
                                (i) => DropdownMenuItem(
                                    value: i + 1,
                                    child: Text(
                                        _surahNames.length > i
                                            ? _surahNames[i]
                                            : 'سورة رقم ${i + 1}',
                                        style: const TextStyle(fontSize: 12)))),
                            onChanged: (v) {
                              if (v != null) unawaited(_changeSurah(v));
                            },
                          ),
                          if (_surahNamesFailed)
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: _loadSurahNames,
                                icon:
                                    const Icon(Icons.refresh_rounded, size: 14),
                                label: const Text('إعادة تحميل أسماء السور',
                                    style: TextStyle(fontSize: 10)),
                              ),
                            ),
                          const SizedBox(height: 9),
                          Expanded(
                              child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: .045),
                                borderRadius: BorderRadius.circular(14)),
                            child: _error != null
                                ? Center(
                                    child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(_error!,
                                          textDirection: TextDirection.rtl,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                              color: muted, fontSize: 11)),
                                      const SizedBox(height: 8),
                                      TextButton.icon(
                                        onPressed: _loading
                                            ? null
                                            : () =>
                                                unawaited(_loadSurah(_surah)),
                                        icon: const Icon(Icons.refresh_rounded,
                                            size: 15),
                                        label: const Text('حاول مرة أخرى'),
                                      ),
                                    ],
                                  ))
                                : _verses.isEmpty
                                    ? const Center(
                                        child: Text('جاري تحميل السورة...',
                                            style: TextStyle(
                                                color: muted, fontSize: 11)))
                                    : SingleChildScrollView(
                                        child: Text(_verses.join(' ۞ '),
                                            textDirection: TextDirection.rtl,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                                fontFamily: 'Georgia',
                                                fontSize: 15,
                                                height: 2,
                                                color: silver))),
                          )),
                          const SizedBox(height: 10),
                          Row(children: [
                            Expanded(
                                child: FilledButton.icon(
                              onPressed: _toggleAudio,
                              icon: Icon(_playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded),
                              label: Text(
                                  _playing ? 'إيقاف مؤقت' : 'تشغيل التلاوة'),
                            )),
                            const SizedBox(width: 8),
                            IconButton.filledTonal(
                                onPressed: () async {
                                  await _player.stop();
                                  if (mounted)
                                    setState(() {
                                      _playing = false;
                                      _audioPaused = false;
                                    });
                                },
                                icon: const Icon(Icons.stop_rounded)),
                          ]),
                          const SizedBox(height: 3),
                          const Text('الغراب واقف بهدوء على جانب الشاشة.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 9, color: muted)),
                          const Text(
                              'اسحبه لمكان مريح، أو اضغط عليه لفتح اللوحة.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 9, color: muted)),
                        ]),
            ],
          ),
        ),
      );
}

class RavenHeadPainter extends CustomPainter {
  const RavenHeadPainter();
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = const Color(0xFF080D18);
    canvas.drawCircle(Offset(s.width / 2, s.height / 2), s.width / 2,
        Paint()..color = const Color(0xFF29384F));
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(s.width * .45, s.height * .55),
            width: 20,
            height: 23),
        p);
    canvas.drawCircle(Offset(s.width * .55, s.height * .32), 9, p);
    final beak = Path()
      ..moveTo(s.width * .69, s.height * .3)
      ..lineTo(s.width * .98, s.height * .43)
      ..lineTo(s.width * .68, s.height * .5)
      ..close();
    canvas.drawPath(beak, Paint()..color = const Color(0xFF05070D));
    canvas.drawCircle(
        Offset(s.width * .6, s.height * .3), 1.8, Paint()..color = silver);
  }

  @override
  bool shouldRepaint(covariant RavenHeadPainter old) => false;
}

