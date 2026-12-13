import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ffi' show AllocatorAlloc, NativeType, Pointer, StructPointer;
import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:ffi/ffi.dart';
import 'package:file_picker/file_picker.dart';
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
// A slim floating dock inspired by the requested desktop reference.
const Size _petWindowSize = Size(540, 94);
const Size _conversationWindowSize = Size(920, 720);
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
        title: 'Nemo',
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
  bool _assistantFullscreen = false;
  Offset _returnPosition = const Offset(80, 22);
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
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    _initializeRoaming();
    _complete = _player.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _playing = false;
          _audioPaused = false;
        });
      }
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
      final scaleFactor = display.scaleFactor?.toDouble() ?? 1.0;
      _desktopScaleFactor = scaleFactor > 0 ? scaleFactor : 1.0;
      _screen = Size(s.width, s.height);
      // The window may have been opened while display information was loading.
      if (mounted && !_panelOpen) {
        _position = _clampedPosition(
          Offset((s.width - _petWindowSize.width) / 2, 22),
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
        _windowMoveInProgress) {
      return;
    }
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
      if (mounted && id == _request) {
        setState(() {
          _loading = false;
          _error = 'تعذر تحميل القرآن. تحقق من الإنترنت.';
        });
      }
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
        if (mounted) {
          setState(() {
            _playing = false;
            _audioPaused = true;
          });
        }
      } else if (_audioPaused) {
        await _player.resume();
        if (mounted) {
          setState(() {
            _playing = true;
            _audioPaused = false;
          });
        }
      } else {
        await _player.play(UrlSource(
            'https://cdn.islamic.network/quran/audio-surah/128/ar.alafasy/$_surah.mp3'));
        if (mounted) {
          setState(() {
            _playing = true;
            _audioPaused = false;
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذر تشغيل التلاوة. حاول مرة أخرى.');
      }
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
    final windowSize = opening ? const Size(390, 590) : _petWindowSize;
    final nextPosition = _clampedPosition(
      !opening && _assistantFullscreen ? _returnPosition : _position,
      windowSize,
    );

    if (opening) {
      _wanderTimer?.cancel();
      _wanderTimer = null;
      _wing.stop();
      _float.stop();
      _idle.stop();
    }

    try {
      if (!opening && _assistantFullscreen) {
        await windowManager.setFullScreen(false);
        _assistantFullscreen = false;
      }
      while (_windowMoveInProgress) {
        await Future<void>.delayed(const Duration(milliseconds: 12));
      }
      await windowManager.setSize(windowSize);
      await windowManager.setPosition(nextPosition);
      if (!mounted) return;

      _position = nextPosition;
      setState(() {
        _panelOpen = opening;
        if (!opening) {
          _assistantMode = false;
          _assistantFullscreen = false;
        }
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
          wasOpen ? const Size(390, 590) : _petWindowSize,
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

  Future<void> _openAssistantFromHud() async {
    if (_panelTransition || !mounted) return;
    _panelTransition = true;
    try {
      _wanderTimer?.cancel();
      _returnPosition = _position;
      await windowManager.setSize(_conversationWindowSize);
      final nextPosition = _clampedPosition(_position, _conversationWindowSize);
      await windowManager.setPosition(nextPosition);
      await windowManager.setFullScreen(true);
      if (!mounted) return;
      _position = nextPosition;
      setState(() {
        _panelOpen = true;
        _assistantMode = true;
        _assistantFullscreen = true;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر فتح المساعد دلوقتي.')),
        );
      }
    } finally {
      _panelTransition = false;
    }
  }

  Future<void> _toggleAssistantFullscreen() async {
    if (_panelTransition || !mounted) return;
    _panelTransition = true;
    try {
      if (_assistantFullscreen) {
        await windowManager.setFullScreen(false);
        await windowManager.setSize(_conversationWindowSize);
        final centered = _clampedPosition(
          Offset(
            (_screen.width - _conversationWindowSize.width) / 2,
            (_screen.height - _conversationWindowSize.height) / 2,
          ),
          _conversationWindowSize,
        );
        await windowManager.setPosition(centered);
        _position = centered;
      } else {
        _returnPosition = _position;
        await windowManager.setSize(_conversationWindowSize);
        await windowManager.setFullScreen(true);
      }
      if (mounted) setState(() => _assistantFullscreen = !_assistantFullscreen);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تغيير حجم نافذة Nemo.')),
        );
      }
    } finally {
      _panelTransition = false;
    }
  }

  void _startFocus(int minutes) {
    _focusTimer?.cancel();
    setState(() {
      _focusMode = true;
      _assistantMode = false;
    });
    _focusTimer = Timer(Duration(minutes: minutes), () {
      if (mounted) setState(() => _focusMode = false);
    });
  }

  Future<void> _pickFocusApp() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['exe'],
    );
    if (file?.path == null) return;
    await Process.start(file!.path!, const []);
    if (mounted) _startFocus(25);
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _focusTimer?.cancel();
    _wanderTimer?.cancel();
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
            GestureDetector(
              onPanUpdate: (d) {
                _wanderTimer?.cancel();
                _position =
                    _clampedPosition(_position + d.delta, _petWindowSize);
                windowManager.setPosition(_position).catchError((_) {});
              },
              onPanEnd: (_) => _startWandering(),
              child: _compactHud(),
            )
          else
            _servicePanel(),
        ]),
      );

  Widget _compactHud() => Container(
        margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 9),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xEE102329), Color(0xF0183437), Color(0xEE101C25)],
          ),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: const Color(0x775AC9CE)),
          boxShadow: const [
            BoxShadow(
                color: Color(0x5539C4C8), blurRadius: 24, spreadRadius: 1),
            BoxShadow(
                color: Colors.black54, blurRadius: 18, offset: Offset(0, 7)),
          ],
        ),
        child: Row(
          children: [
            IconButton(
              tooltip: 'اتكلم مع Nemo',
              onPressed: _openAssistantFromHud,
              icon: Icon(Icons.mic_rounded,
                  color: _assistantMode
                      ? const Color(0xFF76F0E2)
                      : const Color(0xFF74DDE0),
                  size: 21),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _openAssistantFromHud,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _waveform(const Color(0xFF67E0E4)),
                    const SizedBox(width: 15),
                    Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF19343B),
                        border: Border.all(color: const Color(0x8874E2E2)),
                        boxShadow: const [
                          BoxShadow(color: Color(0x6671DEE4), blurRadius: 15),
                        ],
                      ),
                      child: const Center(
                        child: CustomPaint(
                          size: Size(48, 48),
                          painter: NemoBotPainter(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 15),
                    _waveform(const Color(0xFFE2C78E)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 4),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}',
                  style: const TextStyle(
                    color: Color(0xFFE7F4F3),
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    letterSpacing: 1,
                  ),
                ),
                const Text('NEMO • جاهز',
                    style: TextStyle(color: Color(0xFF9CB9BA), fontSize: 9)),
              ],
            ),
            IconButton(
              tooltip: 'الخدمات والإعدادات',
              onPressed: _togglePanel,
              icon: const Icon(Icons.more_horiz_rounded,
                  color: Color(0xFFE5D6AC), size: 23),
            ),
          ],
        ),
      );

  Widget _waveform(Color color) => SizedBox(
        width: 66,
        height: 34,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            for (final height in const [
              5.0,
              10.0,
              16.0,
              24.0,
              14.0,
              20.0,
              8.0,
              13.0,
              5.0
            ])
              Container(
                width: 2.5,
                height: height,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .82),
                  borderRadius: BorderRadius.circular(4),
                ),
              )
          ],
        ),
      );

  Widget _assistantView() => AssistantPanel(
        onMovementChanged: _setMovement,
        onClose: _togglePanel,
        onToggleFullscreen: _toggleAssistantFullscreen,
        isFullscreen: _assistantFullscreen,
      );

  Widget _fullscreenAssistant() => Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0B2429), Color(0xFF14343A), Color(0xFF101F2A)],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: -210,
              right: -100,
              child: IgnorePointer(
                child: Container(
                  width: 580,
                  height: 580,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [Color(0x3355DDE0), Color(0x0033A7B0)],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -240,
              left: -110,
              child: IgnorePointer(
                child: Container(
                  width: 620,
                  height: 620,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [Color(0x223D9AB0), Color(0x003D9AB0)],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 980,
                    maxHeight: 820,
                  ),
                  child: Container(
                    width: double.infinity,
                    height: double.infinity,
                    margin: const EdgeInsets.all(26),
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: const Color(0xC914282E),
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(color: const Color(0x555DD0D0)),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x3326BFC7),
                          blurRadius: 56,
                          spreadRadius: 2,
                        ),
                        BoxShadow(
                          color: Colors.black38,
                          blurRadius: 32,
                          offset: Offset(0, 18),
                        ),
                      ],
                    ),
                    child: _assistantView(),
                  ),
                ),
              ),
            ),
          ],
        ),
      );

  Widget _servicePanel() {
    if (_assistantMode && _assistantFullscreen) return _fullscreenAssistant();
    return Container(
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
                ? _assistantView()
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                        Row(children: [
                          const CustomPaint(
                              size: Size(34, 34), painter: NemoBotPainter()),
                          const SizedBox(width: 10),
                          const Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text('NEMO',
                                    style: TextStyle(
                                        fontSize: 11,
                                        letterSpacing: 2,
                                        fontWeight: FontWeight.bold)),
                                Text('رفيقك الصغير على سطح المكتب',
                                    style:
                                        TextStyle(fontSize: 10, color: muted)),
                              ])),
                          IconButton(
                              tooltip: 'المساعد الصوتي',
                              onPressed: () => setState(
                                  () => _assistantMode = !_assistantMode),
                              icon: const Icon(Icons.record_voice_over_rounded,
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
                        const Text('رفيقك الصغير، جاهز يساعدك بهدوء.',
                            textDirection: TextDirection.rtl,
                            style: TextStyle(fontSize: 11, color: muted)),
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .055),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            textDirection: TextDirection.rtl,
                            children: [
                              const Icon(Icons.schedule_rounded, color: accent),
                              const SizedBox(width: 9),
                              Text(
                                '${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}',
                                style: const TextStyle(
                                    fontSize: 20, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Text('الجهاز يعمل بشكل طبيعي',
                                    textDirection: TextDirection.rtl,
                                    style:
                                        TextStyle(fontSize: 11, color: muted)),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 9),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _focusMode
                                ? const Color(0x332D8055)
                                : Colors.white.withValues(alpha: .04),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                                color: _focusMode
                                    ? const Color(0x8878D6A3)
                                    : Colors.white12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                _focusMode
                                    ? 'وضع التركيز شغال — Nemo مش هينفذ أوامر أثناء الجلسة.'
                                    : 'وضع تركيز للمذاكرة',
                                textDirection: TextDirection.rtl,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 12),
                              ),
                              const SizedBox(height: 3),
                              const Text(
                                'لا يقفل البرامج الأخرى أو يوقف إشعارات ويندوز.',
                                textDirection: TextDirection.rtl,
                                style: TextStyle(fontSize: 10, color: muted),
                              ),
                              const SizedBox(height: 7),
                              Wrap(
                                alignment: WrapAlignment.end,
                                spacing: 6,
                                children: [
                                  for (final minutes in [15, 25, 50])
                                    OutlinedButton(
                                      onPressed: _focusMode
                                          ? null
                                          : () => _startFocus(minutes),
                                      child: Text('$minutes د'),
                                    ),
                                  TextButton.icon(
                                    onPressed: _pickFocusApp,
                                    icon: const Icon(Icons.apps_rounded,
                                        size: 16),
                                    label: const Text('اختار برنامج'),
                                  ),
                                  if (_focusMode)
                                    TextButton(
                                      onPressed: () {
                                        _focusTimer?.cancel();
                                        setState(() => _focusMode = false);
                                      },
                                      child: const Text('إنهاء'),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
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
                              icon: const Icon(Icons.refresh_rounded, size: 14),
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
                                          : () => unawaited(_loadSurah(_surah)),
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
                            label:
                                Text(_playing ? 'إيقاف مؤقت' : 'تشغيل التلاوة'),
                          )),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                              onPressed: () async {
                                await _player.stop();
                                if (mounted) {
                                  setState(() {
                                    _playing = false;
                                    _audioPaused = false;
                                  });
                                }
                              },
                              icon: const Icon(Icons.stop_rounded)),
                        ]),
                        const SizedBox(height: 3),
                        const Text('Nemo ظاهر في شريط صغير أعلى الشاشة.',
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
}

