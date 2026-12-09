import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() => runApp(const MidnightRavenApp());

const ink = Color(0xFF080D18);
const panel = Color(0xCC111A2B);
const silver = Color(0xFFE7ECF5);
const muted = Color(0xFF9AA8BD);

class MidnightRavenApp extends StatelessWidget {
  const MidnightRavenApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Midnight Raven',
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(useMaterial3: true).copyWith(
      scaffoldBackgroundColor: ink,
      colorScheme: const ColorScheme.dark(primary: silver, surface: panel),
      textTheme: ThemeData.dark().textTheme.apply(
        bodyColor: silver, displayColor: silver, fontFamily: 'Georgia'),
    ),
    home: const RavenHome(),
  );
}

class RavenHome extends StatefulWidget {
  const RavenHome({super.key});
  @override
  State<RavenHome> createState() => _RavenHomeState();
}

class _RavenHomeState extends State<RavenHome> with TickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this, duration: const Duration(seconds: 18))..repeat();
  late final AnimationController _audioPulse = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 720));
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<void>? _completeSub;
  Offset _pointer = const Offset(.5, .5);
  int _surah = 1;
  int _surahRequest = 0;
  bool _audioBusy = false;
  bool _loading = false;
  bool _playing = false;
  bool _showAyat = true;
  String? _error;
  String _surahName = 'الفاتحة';
  List<String> _surahNames = [];
  List<String> _verses = [];
  double _glow = .55;

  @override
  void initState() {
    super.initState();
    _loadSurah(1);
    _loadSurahNames();
    _completeSub = _player.onPlayerComplete.listen((_) {
      _audioPulse.stop();
      _audioPulse.value = 0;
      if (mounted) setState(() => _playing = false);
    });
  }

  Future<void> _loadSurahNames() async {
    try {
      final response = await http.get(Uri.parse('https://api.alquran.cloud/v1/surah'));
      if (response.statusCode != 200) return;
      final root = jsonDecode(response.body) as Map<String, dynamic>;
      final data = root['data'] as List<dynamic>;
      if (!mounted) return;
      setState(() {
        _surahNames = data.map((item) =>
          (item as Map<String, dynamic>)['name'] as String? ?? '').toList();
      });
    } catch (_) {
      // Keep the numbered fallback labels if the surah index is unavailable.
    }
  }

  Future<void> _loadSurah(int number) async {
    final request = ++_surahRequest;
    if (mounted) setState(() { _loading = true; _error = null; _surah = number; _verses = []; });
    try {
      final response = await http.get(Uri.parse('https://api.alquran.cloud/v1/surah/$number'));
      if (response.statusCode != 200) throw Exception('تعذر تحميل السورة');
      final root = jsonDecode(response.body) as Map<String, dynamic>;
      final data = root['data'] as Map<String, dynamic>;
      final ayahs = data['ayahs'] as List<dynamic>;
      if (!mounted || request != _surahRequest) return;
      setState(() {
        _surahName = data['name'] as String? ?? 'سورة $number';
        _verses = ayahs.map((a) => (a as Map<String, dynamic>)['text'] as String).toList();
        _loading = false;
      });
    } catch (_) {
      if (mounted && request == _surahRequest) setState(() { _loading = false; _error = 'تعذر تحميل نص القرآن. تحقق من اتصال الإنترنت.'; });
    }
  }

  Future<void> _toggleAudio() async {
    if (_audioBusy) return;
    _audioBusy = true;
    try {
      if (_playing) {
        await _player.pause();
        _audioPulse.stop();
        if (mounted) setState(() => _playing = false);
        return;
      }
      final url = 'https://cdn.islamic.network/quran/audio-surah/128/ar.alafasy/$_surah.mp3';
      await _player.play(UrlSource(url));
      if (!mounted) return;
      _audioPulse.repeat(reverse: true);
      setState(() => _playing = true);
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر تشغيل التلاوة. حاول مرة أخرى.');
    } finally {
      _audioBusy = false;
    }
  }

  @override
  void dispose() {
    _completeSub?.cancel();
    _player.dispose();
    _motion.dispose();
    _audioPulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: MouseRegion(
        onHover: (e) {
          final size = MediaQuery.of(context).size;
          setState(() => _pointer = Offset(
            (e.position.dx / size.width).clamp(0.0, 1.0),
            (e.position.dy / size.height).clamp(0.0, 1.0)));
        },
        child: Stack(fit: StackFit.expand, children: [
          AnimatedBuilder(
            animation: Listenable.merge([_motion, _audioPulse]),
            builder: (_, __) => CustomPaint(
              painter: RavenPainter(t: _motion.value, pointer: _pointer, glow: _glow, audioPulse: _audioPulse.value),
            ),
          ),
          Positioned(
            top: 24, left: 30, right: 30,
            child: Row(children: [
              const RavenMark(size: 28),
              const SizedBox(width: 10),
              const Text('MIDNIGHT RAVEN', style: TextStyle(letterSpacing: 3, fontSize: 11, fontWeight: FontWeight.w600)),
              const Spacer(),
              _glassButton(_showAyat ? 'إخفاء الآيات' : 'إظهار الآيات', Icons.menu_book,
                () => setState(() => _showAyat = !_showAyat)),
            ]),
          ),
          if (_showAyat)
            Positioned(left: 30, bottom: 28, width: math.min(520, MediaQuery.of(context).size.width * .42),
              child: _quranPanel()),
          Positioned(right: 30, bottom: 28, child: _controls()),
          Positioned(right: 34, top: 78, child: _surahPicker()),
          Positioned(left: 30, top: 76,
            child: Text('SILVER NOCTURNE  •  A QUIET PLACE', style: TextStyle(
              color: silver.withOpacity(.45), fontSize: 9, letterSpacing: 2))),
        ]),
      ),
    );
  }

  Widget _glassButton(String label, IconData icon, VoidCallback action) => Material(
    color: Colors.white.withOpacity(.08), borderRadius: BorderRadius.circular(30),
    child: InkWell(onTap: action, borderRadius: BorderRadius.circular(30),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: silver), const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontSize: 11)),
        ]))),
  );

  Widget _surahPicker() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
    decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(24),
      border: Border.all(color: Colors.white.withOpacity(.12))),
    child: DropdownButtonHideUnderline(child: DropdownButton<int>(
      value: _surah, dropdownColor: const Color(0xFF172238), iconEnabledColor: silver,
      style: const TextStyle(color: silver, fontSize: 12),
      items: List.generate(114, (i) => DropdownMenuItem(value: i + 1,
        child: Text(_surahNames.length > i ? _surahNames[i] : 'سورة رقم ' + (i + 1).toString()))),
      onChanged: (v) { if (v != null) { _player.stop(); _audioPulse.stop(); _audioPulse.value = 0; setState(() => _playing = false); _loadSurah(v); } },
    )),
  );

  Widget _quranPanel() => Container(
    constraints: const BoxConstraints(maxHeight: 260),
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
    decoration: BoxDecoration(color: const Color(0xDD0B1220),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: Colors.white.withOpacity(.14)),
      boxShadow: [BoxShadow(color: Colors.black.withOpacity(.25), blurRadius: 35)]),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const Icon(Icons.auto_awesome, size: 15, color: Color(0xFFC9D5E8)),
        const SizedBox(width: 8),
        Text('القرآن الكريم  •  $_surahName', style: const TextStyle(fontSize: 12, color: muted)),
        const Spacer(),
        if (_loading) const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.5)),
      ]),
      const SizedBox(height: 10),
      Expanded(child: _error != null
        ? Center(child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: muted, fontSize: 12)))
        : _verses.isEmpty
          ? const Center(child: Text('اختر سورة لعرض آياتها', style: TextStyle(color: muted)))
          : SingleChildScrollView(child: Text(_verses.join(' ۞ '),
              textAlign: TextAlign.center, textDirection: TextDirection.rtl,
              style: const TextStyle(fontFamily: 'Georgia', fontSize: 19, height: 2.0, color: Color(0xFFF0F3F8))))),
    ]),
  );

  Widget _controls() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
    decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(22),
      border: Border.all(color: Colors.white.withOpacity(.13))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        Text(_playing ? 'التلاوة تعمل' : 'استمع إلى القرآن', style: const TextStyle(fontSize: 12, color: muted)),
        const SizedBox(width: 12),
        IconButton.filled(onPressed: _toggleAudio,
          style: IconButton.styleFrom(backgroundColor: silver, foregroundColor: ink),
          icon: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded)),
        IconButton(onPressed: () async { await _player.stop(); _audioPulse.stop(); _audioPulse.value = 0; setState(() => _playing = false); },
          icon: const Icon(Icons.stop_rounded, color: silver)),
      ]),
      const SizedBox(height: 4),
      Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.brightness_2_outlined, size: 14, color: muted),
        SizedBox(width: 125, child: Slider(value: _glow, onChanged: (v) => setState(() => _glow = v))),
      ]),
    ]),
  );
}


class RavenMark extends StatelessWidget {
  const RavenMark({super.key, this.size = 28});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size, height: size,
    child: CustomPaint(painter: RavenMarkPainter()),
  );
}

class RavenMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 64, sy = size.height / 64;
    canvas.save();
    canvas.scale(sx, sy);
    final feather = Paint()..shader = const LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight,
      colors: [Color(0xFFEAF1FC), Color(0xFF8294B0), Color(0xFF202B3C)],
    ).createShader(const Rect.fromLTWH(5, 5, 54, 54));
    final body = Path()
      ..moveTo(7, 51)..cubicTo(12, 36, 18, 13, 37, 10)
      ..cubicTo(47, 8, 54, 14, 52, 24)
      ..lineTo(62, 31)..lineTo(49, 34)
      ..cubicTo(46, 49, 31, 57, 14, 57)
      ..lineTo(23, 43)..lineTo(7, 51)..close();
    canvas.drawPath(body, feather);
    final wing = Path()
      ..moveTo(13, 48)..cubicTo(25, 31, 39, 28, 49, 35)
      ..cubicTo(39, 48, 26, 53, 13, 48)..close();
    canvas.drawPath(wing, Paint()..color = const Color(0xFF101827));
    canvas.drawCircle(const Offset(43, 20), 3.1,
      Paint()..color = const Color(0xFFF5F8FF));
    canvas.drawCircle(const Offset(44, 20), 1.5,
      Paint()..color = const Color(0xFF080D18));
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant RavenMarkPainter oldDelegate) => false;
}

class RavenPainter extends CustomPainter {
  RavenPainter({required this.t, required this.pointer, required this.glow, required this.audioPulse});
  final double t;
  final Offset pointer;
  final double glow;
  final double audioPulse;

  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset.zero & s;
    final bg = Paint()..shader = const LinearGradient(
      begin: Alignment.topCenter, end: Alignment.bottomCenter,
      colors: [Color(0xFF101A2B), Color(0xFF263449), Color(0xFF080D18)],
      stops: [0, .62, 1]).createShader(rect);
    canvas.drawRect(rect, bg);
    final moon = Offset(s.width * .77, s.height * .23);
    canvas.drawCircle(moon, 76 * glow + 28 + audioPulse * 13, Paint()..color = const Color(0xFFE5EDF9).withOpacity(.055));
    canvas.drawCircle(moon, 48, Paint()..color = const Color(0xFFE7EDF7));
    canvas.drawCircle(moon.translate(19, -10), 44, Paint()..color = const Color(0xFF172236));
    final stars = Paint()..color = Colors.white.withOpacity(.32);
    for (int i = 0; i < 90; i++) {
      final x = ((i * 127.7) % 997) / 997 * s.width;
      final y = ((i * 71.3) % 431) / 431 * s.height * .7;
      canvas.drawCircle(Offset(x, y), i % 9 == 0 ? 1.5 : .7, stars);
    }
    final hill = Path()..moveTo(0, s.height * .78)
      ..quadraticBezierTo(s.width * .22, s.height * .60, s.width * .43, s.height * .78)
      ..quadraticBezierTo(s.width * .70, s.height * .57, s.width, s.height * .76)
      ..lineTo(s.width, s.height)..lineTo(0, s.height)..close();
    canvas.drawPath(hill, Paint()..color = const Color(0xFF101A2A));
    _castle(canvas, s, s.width * .15, s.height * .49, .85);
    _castle(canvas, s, s.width * .78, s.height * .45, 1.08);
    final cx = s.width * (.51 + (pointer.dx - .5) * .025);
    final cy = s.height * .72;
    final bob = math.sin(t * math.pi * 2) * 5 + audioPulse * 3;
    final raven = Paint()..color = const Color(0xFF05080F);
    final feather = Paint()..color = const Color(0xFF202B3B);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy + 85), width: 280, height: 30),
      Paint()..color = Colors.black.withOpacity(.28));
    canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy + 28 + bob), width: 190, height: 145), raven);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx - 6, cy - 15 + bob), width: 118, height: 145), feather);
    canvas.drawCircle(Offset(cx + 5, cy - 91 + bob), 62, raven);
    final beak = Path()..moveTo(cx + 55, cy - 92 + bob)
      ..lineTo(cx + 139, cy - 64 + bob)..lineTo(cx + 62, cy - 53 + bob)..close();
    canvas.drawPath(beak, raven);
    final eye = Offset(cx + 26 + (pointer.dx - .5) * 9, cy - 96 + bob + (pointer.dy - .5) * 5);
    canvas.drawCircle(eye, 10, Paint()..color = const Color(0xFFF1F4FA));
    canvas.drawCircle(eye.translate(2, 0), 5, Paint()..color = const Color(0xFF080D18));
    canvas.drawCircle(eye.translate(3, -2), 1.6, Paint()..color = Colors.white);
    final wing = Path()..moveTo(cx - 78, cy - 2 + bob)
      ..quadraticBezierTo(cx - 12, cy - 58 + bob, cx + 43, cy + 30 + bob)
      ..quadraticBezierTo(cx - 15, cy + 69 + bob, cx - 78, cy - 2 + bob)..close();
    canvas.drawPath(wing, Paint()..color = const Color(0xFF0A101C));
    canvas.drawPath(Path()..moveTo(cx - 55, cy + 2 + bob)
      ..quadraticBezierTo(cx - 10, cy - 25 + bob, cx + 20, cy + 22 + bob),
      Paint()..color = const Color(0xFF536177).withOpacity(.7)
        ..style = PaintingStyle.stroke..strokeWidth = 2);
  }

  void _castle(Canvas c, Size s, double x, double y, double scale) {
    final p = Paint()..color = const Color(0xFF090F1B);
    final w = 92 * scale, h = 230 * scale;
    c.drawRect(Rect.fromLTWH(x, y, w, h), p);
    c.drawPath(Path()..moveTo(x - 10 * scale, y)..lineTo(x + w / 2, y - 80 * scale)
      ..lineTo(x + w + 10 * scale, y)..close(), p);
    c.drawRect(Rect.fromLTWH(x + 12 * scale, y + 40 * scale, 7 * scale, 25 * scale),
      Paint()..color = const Color(0xFF26364B));
    c.drawRect(Rect.fromLTWH(x + 61 * scale, y + 100 * scale, 8 * scale, 22 * scale),
      Paint()..color = const Color(0xFF26364B));
  }

  @override
  bool shouldRepaint(covariant RavenPainter old) =>
    old.t != t || old.pointer != pointer || old.glow != glow || old.audioPulse != audioPulse;
}
