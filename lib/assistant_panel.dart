import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:url_launcher/url_launcher.dart';

const _muted = Color(0xFF9AA8BD);
const _accent = Color(0xFF9EB4D2);

enum RavenMovementCommand { fly, stop }

RavenMovementCommand? parseRavenMovementCommand(String input) {
  final message = input.trim().toLowerCase();
  if (message.contains('مش عايز') ||
      message.contains('مش عايزة') ||
      message.contains('ما ') ||
      message.startsWith('لا ')) {
    return null;
  }
  if (RegExp(
          r'(?:^|\s)(?:قف|اقف|تقف|اثبت|خليك مكانك|اوقف الحركة|أوقف الحركة|وقف الحركة|بطل حركة|توقف)(?:$|\s|[،,.!?؟])')
      .hasMatch(message)) {
    return RavenMovementCommand.stop;
  }
  if (RegExp(
          r'(?:^|\s)(?:طير|اطير|تطير|حلق|حلّق|تحلق|تحرك|تتحرك|اتحرك|ابدأ الحركة|فوق النوافذ)(?:$|\s|[،,.!?؟])')
      .hasMatch(message)) {
    return RavenMovementCommand.fly;
  }
  return null;
}

class AssistantPanel extends StatefulWidget {
  const AssistantPanel({
    super.key,
    required this.onBack,
    required this.onClose,
    required this.onMovementChanged,
  });
  final VoidCallback onBack;
  final VoidCallback onClose;
  final ValueChanged<bool> onMovementChanged;

  @override
  State<AssistantPanel> createState() => _AssistantPanelState();
}

class _AssistantPanelState extends State<AssistantPanel> {
  final _speech = stt.SpeechToText();
  final _tts = FlutterTts();
  final _input = TextEditingController();
  bool _listening = false;
  bool _busy = false;
  String _reply = 'أهلًا بيك! أنا الغراب. اكتبلي أو اضغط الميكروفون واتكلم.';

  @override
  void initState() {
    super.initState();
    _setupVoice();
  }

  Future<void> _setupVoice() async {
    try {
      await _tts.setLanguage('ar-EG');
      await _tts.setSpeechRate(0.48);
      await _tts.setVolume(1.0);
    } catch (_) {}
  }

  Future<void> _speak(String value) async {
    try {
      await _tts.stop();
      await _tts.speak(value);
    } catch (_) {}
  }

  Future<void> _listen() async {
    if (_busy || _listening) return;
    try {
      final available = await _speech.initialize(
        onStatus: (status) {
          if (mounted) setState(() => _listening = status == 'listening');
        },
        onError: (_) {
          if (mounted) {
            setState(() {
              _listening = false;
              _reply =
                  'مش قادر أسمعك. راجع إذن الميكروفون وإعدادات التعرف على الكلام في ويندوز.';
            });
          }
        },
      );
      if (!mounted) return;
      if (!available) {
        setState(() => _reply =
            'التعرف على الصوت مش متاح على الجهاز حاليًا. تقدر تكتبلي بدل الكلام.');
        return;
      }
      final locales = await _speech.locales();
      if (!mounted) return;
      String? arabicLocaleId;
      for (final locale in locales) {
        if (locale.localeId.toLowerCase() == 'ar-eg') {
          arabicLocaleId = locale.localeId;
          break;
        }
      }
      if (arabicLocaleId == null) {
        for (final locale in locales) {
          if (locale.localeId.toLowerCase().startsWith('ar')) {
            arabicLocaleId = locale.localeId;
            break;
          }
        }
      }
      if (arabicLocaleId == null) {
        setState(() {
          _listening = false;
          _reply =
              'مفيش حزمة تعرّف صوت عربي مثبتة في ويندوز. تقدر تكتبلي بدل الكلام أو تثبّت دعم الكلام العربي من إعدادات اللغة.';
        });
        return;
      }
      setState(() => _listening = true);
      await _speech.listen(
        listenOptions: stt.SpeechListenOptions(localeId: arabicLocaleId),
        onResult: (result) {
          if (!mounted) return;
          _input.text = result.recognizedWords;
          if (result.finalResult) {
            setState(() => _listening = false);
            _handle(_input.text);
          }
        },
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _listening = false;
          _reply = 'حصلت مشكلة في تشغيل الميكروفون.';
        });
      }
    }
  }

  Future<void> _handle(String raw) async {
    final message = raw.trim().toLowerCase();
    if (message.isEmpty || _busy) return;
    setState(() => _busy = true);
    String answer;
    try {
      final movementCommand = parseRavenMovementCommand(message);
      if (movementCommand == RavenMovementCommand.stop) {
        widget.onMovementChanged(false);
        answer = 'حاضر، وقفت في مكاني.';
      } else if (movementCommand == RavenMovementCommand.fly) {
        widget.onMovementChanged(false);
        answer = 'هفضل واقف على الجنب بهدوء. تقدر تسحبني لمكان تاني.';
      } else if (message.contains('افتح') &&
          (message.contains('المفكرة') || message.contains('نوت باد'))) {
        await Process.start('notepad.exe', []);
        answer = 'فتحتلك المفكرة.';
      } else if (message.contains('افتح') &&
          (message.contains('الحاسبة') || message.contains('الآلة الحاسبة'))) {
        await Process.start('calc.exe', []);
        answer = 'الحاسبة اتفتحت.';
      } else if (message.contains('افتح') &&
          (message.contains('الملفات') || message.contains('مستكشف الملفات'))) {
        await Process.start('explorer.exe', []);
        answer = 'فتحت مستكشف الملفات.';
      } else if (message.contains('سبوتيفاي') || message.contains('spotify')) {
        final search = raw
            .replaceAll(
              RegExp(
                  r'(?:افتح|شغل|شغّل|ابحث عن|ابحث|دور على|دور|عن|على|في|أغنية|اغنية|سبوتيفاي|spotify)',
                  caseSensitive: false),
              ' ',
            )
            .trim();
        final uri = search.isEmpty
            ? Uri.parse('https://open.spotify.com')
            : Uri.parse(
                'https://open.spotify.com/search/${Uri.encodeComponent(search)}');
        final opened =
            await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (!opened) throw Exception('Could not open Spotify');
        answer = search.isEmpty
            ? 'فتحت Spotify. سجّل دخولك هناك لو حابب.'
            : 'دورتلك على Spotify عن: $search. اختار الأغنية من الصفحة عشان تشغلها.';
      } else if (message.contains('يوتيوب') || message.contains('youtube')) {
        final search = raw
            .replaceAll(
              RegExp(
                  r'(?:افتح|شغل|شغّل|ابحث عن|ابحث|دور على|دور|عن|على|في|فيديو|يوتيوب|youtube)',
                  caseSensitive: false),
              ' ',
            )
            .trim();
        final uri = search.isEmpty
            ? Uri.parse('https://www.youtube.com')
            : Uri.https(
                'www.youtube.com', '/results', {'search_query': search});
        final opened =
            await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (!opened) throw Exception('Could not open YouTube');
        answer = search.isEmpty
            ? 'فتحت يوتيوب في المتصفح.'
            : 'دورتلك على يوتيوب عن: $search.';
      } else if ((message.contains('افتح') || message.contains('facebook')) &&
          (message.contains('فيسبوك') || message.contains('facebook'))) {
        final opened = await launchUrl(Uri.parse('https://www.facebook.com'),
            mode: LaunchMode.externalApplication);
        if (!opened) throw Exception('Could not open Facebook');
        answer = 'فتحت فيسبوك في المتصفح. تسجيل الدخول بيكون من الموقع الرسمي.';
      } else if (message.contains('افتح') &&
          (message.contains('جوجل') || message.contains('google'))) {
        final opened = await launchUrl(Uri.parse('https://www.google.com'),
            mode: LaunchMode.externalApplication);
        if (!opened) throw Exception('Could not open Google');
        answer = 'فتحت جوجل في المتصفح.';
      } else if (message.contains('السلام') ||
          message.contains('ازيك') ||
          message.contains('إزيك')) {
        answer = 'وعليكم السلام! أنا موجود. تحب نعمل إيه النهارده؟';
      } else if (message.contains('اسمك')) {
        answer = 'أنا Midnight Raven، رفيقك المساعد على سطح المكتب.';
      } else if (message.contains('شكرا') || message.contains('شكرًا')) {
        answer = 'العفو! تحت أمرك.';
      } else {
        answer =
            'سمعتك: "$raw". أقدر أتحكم في حركتي، أفتح المفكرة والحاسبة والملفات، وأفتح أو أبحث في Spotify وYouTube وGoogle وFacebook.';
      }
    } catch (_) {
      answer = 'معرفتش أنفذ الطلب. اتأكد إن البرنامج أو المتصفح متاح.';
    }
    if (!mounted) return;
    setState(() {
      _reply = answer;
      _busy = false;
    });
    await _speak(answer);
  }

  @override
  void dispose() {
    _speech.cancel();
    _tts.stop();
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            const Icon(Icons.record_voice_over_rounded,
                color: _accent, size: 18),
            const SizedBox(width: 7),
            const Expanded(
              child: Text('المساعد الصوتي',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            ),
            IconButton(
              tooltip: 'إغلاق لوحة الغراب',
              visualDensity: VisualDensity.compact,
              onPressed: widget.onClose,
              icon: const Icon(Icons.close, size: 18),
            ),
          ]),
          const SizedBox(height: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .055),
                borderRadius: BorderRadius.circular(14),
              ),
              child: SingleChildScrollView(
                child: Text(_reply,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(fontSize: 13, height: 1.8)),
              ),
            ),
          ),
          const SizedBox(height: 9),
          const Text(
              'جرّب: اطير • اقف مكاني • شغّل أغاني فيروز على سبوتيفاي • دور على فيديو طبخ في يوتيوب',
              textDirection: TextDirection.rtl,
              style: TextStyle(fontSize: 10, color: _muted, height: 1.7)),
          const SizedBox(height: 8),
          TextField(
            controller: _input,
            textDirection: TextDirection.rtl,
            style: const TextStyle(fontSize: 12),
            decoration: InputDecoration(
              hintText: 'اكتب للغراب...',
              hintTextDirection: TextDirection.rtl,
              filled: true,
              fillColor: Colors.white.withValues(alpha: .06),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            onSubmitted: _busy ? null : _handle,
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
                child: FilledButton.icon(
              onPressed: _busy ? null : () => _handle(_input.text),
              icon: const Icon(Icons.send_rounded, size: 16),
              label: Text(_busy ? 'جاري التنفيذ...' : 'إرسال'),
            )),
            const SizedBox(width: 7),
            IconButton.filledTonal(
              tooltip: _listening ? 'إيقاف الاستماع' : 'اتكلم',
              onPressed: _busy
                  ? null
                  : _listening
                      ? () async {
                          await _speech.stop();
                          if (mounted) setState(() => _listening = false);
                        }
                      : _listen,
              icon: Icon(_listening ? Icons.mic : Icons.mic_none_rounded),
            ),
            IconButton.filledTonal(
              tooltip: 'اقرأ الرد',
              onPressed: _busy ? null : () => _speak(_reply),
              icon: const Icon(Icons.volume_up_rounded),
            ),
          ]),
          const SizedBox(height: 7),
          TextButton.icon(
            onPressed: widget.onBack,
            icon: const Icon(Icons.arrow_back, size: 15),
            label: const Text('الرجوع للقرآن'),
          ),
          const Text(
              'يفتح الخدمات في متصفحك؛ ربط الحساب والتحكم المباشر غير مفعّلين حاليًا.',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 9, color: _muted)),
        ],
      );
}
