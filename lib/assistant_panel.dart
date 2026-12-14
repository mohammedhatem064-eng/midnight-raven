import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:url_launcher/url_launcher.dart';

const _muted = Color(0xFF9AA8BD);
const _accent = Color(0xFF9EB4D2);
const _localModelName = 'qwen3.5:4b';
final _ollamaTagsUri = Uri.parse('http://127.0.0.1:11434/api/tags');
final _ollamaChatUri = Uri.parse('http://127.0.0.1:11434/api/chat');

String _normalizeArabic(String value) => value
    .toLowerCase()
    .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
    .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll(RegExp(r'[،,.!?؟؛:]+'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

bool _containsAny(String value, Iterable<String> words) =>
    words.any(value.contains);

const _weekdaysEgyptian = [
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];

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
    required this.onClose,
    required this.onMovementChanged,
    required this.focusMode,
  });
  final VoidCallback onClose;
  final ValueChanged<bool> onMovementChanged;
  final bool focusMode;

  @override
  State<AssistantPanel> createState() => _AssistantPanelState();
}

class _AssistantPanelState extends State<AssistantPanel> {
  final _speech = stt.SpeechToText();
  final _tts = FlutterTts();
  final _input = TextEditingController();
  bool _listening = false;
  bool _busy = false;
  bool _autoListen = true;
  int _replyCursor = 0;
  String? _lastOpenedApp;
  String _reply = 'أنا سامعك، قولّي عايزني أشغّلك إيه؟';
  bool _localAiReady = false;
  String _localAiStatus = 'الذكاء المحلي مش متصل؛ الردود الأساسية متاحة.';
  final List<Map<String, String>> _localChat = [];

  @override
  void initState() {
    super.initState();
    unawaited(_refreshLocalAiStatus());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startConversation();
    });
  }

  Future<void> _refreshLocalAiStatus() async {
    if (!Platform.isWindows) return;
    try {
      final response =
          await http.get(_ollamaTagsUri).timeout(const Duration(seconds: 2));
      if (response.statusCode != 200) throw const FormatException();
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final models = (data['models'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((model) => model['name']?.toString() ?? '')
          .toSet();
      final ready = models.contains(_localModelName);
      if (!mounted) return;
      setState(() {
        _localAiReady = ready;
        _localAiStatus = ready
            ? 'ذكاء محلي جاهز • المحادثة بتفضل على الجهاز.'
            : 'Ollama متصل؛ حمّل النموذج $_localModelName لتفعيل المحادثة الذكية.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _localAiReady = false;
        _localAiStatus = 'الذكاء المحلي مش متصل؛ الردود الأساسية متاحة.';
      });
    }
  }

  Future<String?> _askLocalModel(String prompt) async {
    try {
      final messages = <Map<String, String>>[
        {
          'role': 'system',
          'content':
              'أنت Nemo، مساعد محلي لطيف. رد بالمصري وبوضوح، وافهم سياق آخر الرسائل. لا تدّعي إنك فتحت برنامج أو نفذت فعلًا؛ أوامر البرامج تُنفذ فقط بواسطة التطبيق. لو مش متأكد اسأل سؤالًا قصيرًا. لا تخترع معلومات حديثة أو بيانات شخصية.',
        },
        ..._localChat,
        {'role': 'user', 'content': prompt},
      ];
      final response = await http
          .post(
            _ollamaChatUri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'model': _localModelName,
              'messages': messages,
              'stream': false,
              'keep_alive': '5m',
              'options': {'num_ctx': 4096, 'temperature': 0.7},
            }),
          )
          .timeout(const Duration(minutes: 3));
      if (response.statusCode != 200) {
        await _refreshLocalAiStatus();
        return null;
      }
      final payload = jsonDecode(response.body) as Map<String, dynamic>;
      final message = payload['message'] as Map<String, dynamic>?;
      final answer = message?['content']?.toString().trim();
      if (answer == null || answer.isEmpty) return null;
      _localChat
        ..add({'role': 'user', 'content': prompt})
        ..add({'role': 'assistant', 'content': answer});
      if (_localChat.length > 10) {
        _localChat.removeRange(0, _localChat.length - 10);
      }
      return answer;
    } catch (_) {
      if (mounted) {
        setState(() {
          _localAiReady = false;
          _localAiStatus = 'Ollama مش بيرد؛ اتأكد إنه شغال.';
        });
      }
      return null;
    }
  }

  Future<void> _startConversation() async {
    if (!Platform.isWindows) await _setupVoice();
    if (!mounted) return;
    if (!Platform.isWindows) await _speak(_reply);
    if (mounted) await _listen();
  }

  Future<void> _setupVoice() async {
    // flutter_tts has caused a native access violation on this Windows build.
    // Keep its Windows plugin path disabled until it can be replaced safely.
    if (Platform.isWindows) return;
    try {
      await _tts.setLanguage('ar-EG');
      await _tts.setSpeechRate(0.48);
      await _tts.setVolume(1.0);
    } catch (_) {}
  }

  Future<void> _speak(String value) async {
    if (Platform.isWindows) return;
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
    final message = _normalizeArabic(raw);
    if (message.isEmpty || _busy) return;
    if (widget.focusMode) {
      setState(() {
        _reply = 'وضع التركيز شغال؛ هسيبك تذاكر لحد ما الجلسة تخلص.';
        _input.clear();
      });
      return;
    }
    if (_listening) {
      await _speech.stop();
    }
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
      } else if (_containsAny(message, const [
        'افتحلي اللي فاتح',
        'افتح الحاجات اللي فاتح',
        'رجعلي النوافذ',
        'رجع النوافذ',
      ])) {
        answer =
            'فاهم إنك عايز ترجع للنوافذ المفتوحة. قولّي اسم البرنامج اللي عايز توصله، زي Chrome أو Word، وأنا أحاول أفتحهولك.';
      } else if (_containsAny(message, const [
            'افتح',
            'افتحلي',
            'شغل',
            'شغللي',
            'هاتلي',
            'هات',
            'وريني',
            'جيبلي',
            'ممكن اشوف',
          ]) &&
          _containsAny(message, const [
            'المفكره',
            'نوت باد',
            'notepad',
            'الحاسبه',
            'اله الحاسبه',
            'calculator',
            'الملفات',
            'مستكشف الملفات',
            'file explorer',
            'الرسام',
            'paint',
            'مدير المهام',
            'task manager',
            'وورد',
            'word',
            'اكسل',
            'excel',
            'باوربوينت',
            'powerpoint',
            'vs code',
            'visual studio code',
            'كود',
          ])) {
        final app = _matchDesktopApp(message);
        if (app == null) {
          answer =
              'مش عارف أحدد التطبيق من كلامك. قولّي اسمه بالظبط وأنا أجرّب أفتحه.';
        } else {
          await Process.start(app.$1, [], runInShell: false);
          _lastOpenedApp = app.$2;
          answer = _pick([
            'تمام، فتحتلك ${app.$2}.',
            '${app.$2} بقت قدامك، اتفضل.',
            'حاضر، ${app.$2} اشتغل. عايز أفتحلك حاجة تانية؟',
          ]);
        }
      } else if ((_containsAny(message, const ['سبوتيفاي', 'spotify']) &&
              _containsAny(
                  message, const ['افتح', 'شغل', 'دور', 'ابحث', 'هات'])) ||
          (message.contains('spotify') && message.contains('search'))) {
        final search = _searchTerms(raw);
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
      } else if (_containsAny(message, const ['يوتيوب', 'youtube']) &&
          _containsAny(message, const ['افتح', 'شغل', 'دور', 'ابحث', 'هات'])) {
        final search = _searchTerms(raw);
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
      } else if (_containsAny(message, const [
            'جيميل',
            'gmail',
            'ايميل',
            'ايميلات',
            'البريد الالكتروني',
          ]) &&
          _containsAny(message, const ['افتح', 'هات', 'وريني', 'شغل'])) {
        final opened = await launchUrl(Uri.parse('https://mail.google.com'),
            mode: LaunchMode.externalApplication);
        if (!opened) throw Exception('Could not open Gmail');
        answer = 'فتحت Gmail في المتصفح. حسابك مش مربوط بـ Nemo.';
      } else if (_containsAny(message, const ['جوجل درايف', 'google drive', 'درايف']) &&
          _containsAny(message, const ['افتح', 'هات', 'وريني', 'شغل'])) {
        final opened = await launchUrl(Uri.parse('https://drive.google.com'),
            mode: LaunchMode.externalApplication);
        if (!opened) throw Exception('Could not open Google Drive');
        answer = 'فتحت Google Drive في المتصفح. Nemo مش بيقرأ ملفاتك.';
      } else if (_containsAny(message,
              const ['تقويم جوجل', 'جوجل كالندر', 'google calendar']) &&
          _containsAny(message, const ['افتح', 'هات', 'وريني', 'شغل'])) {
        final opened = await launchUrl(Uri.parse('https://calendar.google.com'),
            mode: LaunchMode.externalApplication);
        if (!opened) throw Exception('Could not open Google Calendar');
        answer = 'فتحت تقويم Google في المتصفح. الحساب مش مربوط بالتطبيق.';
      } else if (_containsAny(
              message, const ['خرائط جوجل', 'جوجل مابس', 'google maps']) &&
          _containsAny(message, const ['افتح', 'دور', 'ابحث', 'هات', 'شغل'])) {
        final query = _searchTerms(raw);
        final uri = query.isEmpty
            ? Uri.parse('https://maps.google.com')
            : Uri.https('www.google.com', '/maps/search/',
                {'api': '1', 'query': query});
        final opened =
            await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (!opened) throw Exception('Could not open Google Maps');
        answer = query.isEmpty
            ? 'فتحت خرائط Google في المتصفح.'
            : 'دورتلك على $query في خرائط Google.';
      } else if (_containsAny(message, const ['افتح', 'هات', 'وريني']) &&
          _containsAny(message, const ['فيسبوك', 'facebook'])) {
        final opened = await launchUrl(Uri.parse('https://www.facebook.com'),
            mode: LaunchMode.externalApplication);
        if (!opened) throw Exception('Could not open Facebook');
        answer = 'فتحت فيسبوك في المتصفح. تسجيل الدخول بيكون من الموقع الرسمي.';
      } else if (_containsAny(message, const ['افتح', 'دور', 'ابحث', 'هات']) &&
          _containsAny(message, const ['جوجل', 'google'])) {
        final query = _searchTerms(raw);
        final uri = query.isEmpty
            ? Uri.parse('https://www.google.com')
            : Uri.https('www.google.com', '/search', {'q': query});
        final opened =
            await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (!opened) throw Exception('Could not open Google');
        answer = query.isEmpty
            ? 'فتحت جوجل في المتصفح.'
            : 'دورتلك على جوجل عن: $query.';
      } else if (_containsAny(
          message, const ['الساعه', 'الوقت كام', 'كام الساعه'])) {
        final now = DateTime.now();
        final hour = now.hour % 12 == 0 ? 12 : now.hour % 12;
        answer =
            'الساعة دلوقتي $hour:${now.minute.toString().padLeft(2, '0')} ${now.hour < 12 ? 'الصبح' : 'بالليل'}.';
      } else if (_containsAny(
          message, const ['النهارده كام', 'تاريخ النهارده', 'النهارده ايه'])) {
        final now = DateTime.now();
        answer =
            'النهارده ${_weekdaysEgyptian[now.weekday - 1]}، ${now.day}/${now.month}/${now.year}.';
      } else if (_localAiReady) {
        answer = await _askLocalModel(raw) ??
            'مش قادر أوصل للنموذج المحلي دلوقتي. اتأكد إن Ollama شغال وحاول تاني.';
      } else if (_containsAny(message,
          const ['ازيك', 'عامل ايه', 'عامله ايه', 'اخبارك', 'السلام عليكم'])) {
        answer = _pick([
          'وعليكم السلام يا صاحبي! أنا تمام، إنت عامل إيه؟',
          'الحمد لله كويس، منورني! أساعدك في إيه؟',
          'أنا تمام وزي الفل. قولّي محتاج إيه.',
        ]);
      } else if (_containsAny(message, const ['اسمك', 'انت مين', 'مين انت'])) {
        answer =
            'أنا Nemo، مساعدك الصغير على الكمبيوتر. أقدر أفتح شوية برامج ومواقع وأرد عليك بالمصري.';
      } else if (_containsAny(message, const [
        'صباح الخير',
        'صباح النور',
        'مساء الخير',
        'مساء النور',
        'هاي',
        'هالو',
        'اهلا',
        'أهلا',
      ])) {
        answer = _pick([
          'أهلًا بيك! يومك ماشي عامل إيه؟',
          'يا صباح الفل! محتاج أساعدك في إيه؟',
          'أهلًا! أنا جاهز، قولّي نبدأ بإيه.',
          'مساء النور عليك. تحب أفتحلك حاجة ولا نرغي شوية؟',
        ]);
      } else if (_containsAny(message, const [
        'تصبح على خير',
        'تصبحي على خير',
        'هروح انام',
        'انا هنام',
      ])) {
        answer = _pick([
          'تصبح على خير، نام وارتاح كويس.',
          'ليلة هادية عليك. اقفل الشاشة وخد راحتك.',
          'نوم هادي وأحلام لطيفة. هفضل هنا لما ترجع تفتحني.',
        ]);
      } else if (_containsAny(message, const [
        'عندي امتحان',
        'اذاكر ازاي',
        'اذاكر ازاي',
        'عايز اذاكر',
        'عايزه اذاكر',
        'مش عارف اذاكر',
        'مش عارفه اذاكر',
      ])) {
        answer = _pick([
          'تعالى نقسمها: ابعت اسم المادة والوقت المتاح، ونرتب أهم جزء الأول. ابدأ بـ 25 دقيقة تركيز وبعدها راحة قصيرة.',
          'ابدأ بأصغر خطوة: افتح الدرس وحدد 3 عناوين، ذاكر عنوان واحد 25 دقيقة، وبعدها اختبر نفسك من غير ما تبص.',
          'مفيش داعي تلم المنهج مرة واحدة. قولّي المادة وفاضل قد إيه، وأساعدك تعمل خطة واقعية.',
        ]);
      } else if (_containsAny(message, const [
        'اشرحلي',
        'اشرح لي',
        'فهمني',
        'مش فاهم الدرس',
        'مش فاهمه الدرس',
        'مش فاهم الجزء',
      ])) {
        answer = _pick([
          'أكيد. ابعتلي اسم الدرس أو انسخ الجزء اللي واقف معاك، وأنا أرتبهولك في نقاط وأسألك عليه سؤال صغير.',
          'قولّي المادة واسم الفكرة، أو ابعت صورة/نص السؤال لو متاح هنا، ونمشي فيها واحدة واحدة.',
          'حاضر. ابعت الجزء اللي مش واضح، وهشرحهولك بكلام بسيط ومثال.',
        ]);
      } else if (_containsAny(message, const [
        'الجو عامل ايه',
        'الطقس',
        'درجه الحراره',
        'هتمطر',
      ])) {
        answer =
            'مش متصل بمصدر طقس مباشر دلوقتي، فمش هخمن. افتح تطبيق الطقس أو قولّي أفتحلك المتصفح تدور على طقس منطقتك.';
      } else if (_containsAny(message, const [
        'انت بتحس',
        'انت زعلان',
        'بتحبني',
        'بتحبنى',
        'بتكرهني',
      ])) {
        answer = _pick([
          'أنا برنامج ومش عندي مشاعر زي البشر، بس أقدر أسمعك وأساعدك باحترام ومن غير حكم.',
          'مش بحس فعليًا، لكن دوري أكون مساعد لطيف وأركز في اللي محتاجه.',
          'أنا Nemo، مش شخص حقيقي، بس أقدر أساعدك ونخلي الكلام بسيط ومريح.',
        ]);
      } else if (_containsAny(message, const [
        'بتفتكرني',
        'فاكرني',
        'فاكر انا مين',
        'عارفني',
      ])) {
        answer =
            'أقدر أتابع الكلام اللي في الجلسة دي، لكن مش عندي ذاكرة شخصية دائمة عنك في النسخة المحلية.';
      } else if (_containsAny(
          message, const ['تقدر تعمل ايه', 'بتعرف تعمل ايه', 'ساعدني'])) {
        answer =
            'أقدر أفتح المفكرة والحاسبة ومستكشف الملفات والرسام ومدير المهام وWord وExcel وPowerPoint وVS Code، وأفتح YouTube وSpotify وGmail وGoogle Drive والتقويم والخرائط في المتصفح. الحسابات مش مربوطة بـ Nemo. جرّب تقول: «افتحلي Gmail» أو «دورلي على فيديو طبخ في YouTube».';
      } else if (_containsAny(message, const ['شكرا', 'تسلم', 'حبيبي', 'كتر خيرك'])) {
        answer = _pick([
          'العفو يا كبير، تحت أمرك.',
          'حبيبي! أنا موجود.',
          'ولا يهمك، أي خدمة.'
        ]);
      } else if (_containsAny(message, const ['نكتة', 'ضحكني', 'قول حاجه تضحك'])) {
        answer = _pick([
          'مرة كمبيوتر بردان، قفل الويندوز عشان يدفى.',
          'واحد بيذاكر قدام المراية، قال لنفسه: إنت مستواك بيعكس نفسه.',
          'مرة واحد اشترى سرير دورين، نام تحت عشان ما يحبش يطلع على الناس.',
          'مرة ملف راح للدكتور، قاله: عندي ضغط. قاله: طب فك الضغط الأول.',
        ]);
      } else if (_containsAny(message, const ['انت جامد', 'عاش', 'برافو', 'شطور', 'شطوره'])) {
        answer = _pick([
          'حبيبي، ده من ذوقك! أعملك إيه كمان؟',
          'تسلم يا صاحبي، لسه عندي حركات تانية.',
          'عاش كلامك! قولّي نكمل في إيه.',
        ]);
      } else if (_containsAny(message, const ['مش فاهم', 'مش فاهمه', 'بذاكر', 'مذاكره'])) {
        answer = _pick([
          'ولا يهمك، ابعتلي اسم المادة أو اكتب الجزء اللي واقف معاك، وأنا أساعدك ترتبه وأشرحه ببساطة.',
          'تمام، نمسكها حتة حتة. ابعتلي السؤال أو عنوان الدرس ونبدأ من الأساس.',
          'خد وقتك. ابعت الجزء الصعب، وأنا أساعدك تطلع منه الفكرة الرئيسية الأول.',
        ]);
      } else if (_containsAny(message, const ['زهقان', 'مخنوق', 'متضايق', 'تعبان'])) {
        answer = _pick([
          'مالك بس؟ خد نفس وقلّي تحب أساعدك في حاجة ولا نتكلم شوية؟',
          'أنا معاك. تحب أفتحلك حاجة تغيّر جو ولا تحكيلي اللي مضايقك؟',
          'يوم تقيل؟ نقدر ناخدها واحدة واحدة. محتاج مني إيه دلوقتي؟',
        ]);
      } else if (_containsAny(message, const ['افتحه تاني', 'افتحها تاني', 'عيد فتحه', 'عيد فتحها']) && _lastOpenedApp != null) {
        final app = _matchDesktopApp(_lastOpenedApp!.toLowerCase());
        if (app == null) {
          answer = 'مش فاكر أمر فتح صالح للتطبيق ده. قولّي اسمه تاني.';
        } else {
          await Process.start(app.$1, [], runInShell: false);
          answer = 'حاضر، فتحتلك ${app.$2} تاني.';
        }
      } else {
        answer = _pick([
          'فاهم إنك بتقول: "$raw"، بس محتاج توضحلي عايز أعمل إيه بالظبط. ممكن تكتبلي اسم برنامج أو موقع.',
          'وصلتني رسالتك يا صاحبي. لو قصدك أفتح برنامج، قول مثلًا: «افتحلي Word» أو «دورلي على أغنية في Spotify».',
          'مش عايز أخمّن وأعمل حاجة غلط. وضّحلي اسم التطبيق أو المطلوب وأنا أحاول أساعدك.',
        ]);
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
    if (_autoListen && mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (mounted) await _listen();
    }
  }

  String _pick(List<String> options) {
    final answer = options[_replyCursor % options.length];
    _replyCursor++;
    return answer;
  }

  (String, String)? _matchDesktopApp(String message) {
    const apps = <(String, String, List<String>)>[
      ('notepad.exe', 'المفكرة', ['المفكره', 'نوت باد', 'notepad']),
      ('calc.exe', 'الحاسبة', ['الحاسبه', 'اله الحاسبه', 'calculator', 'calc']),
      (
        'explorer.exe',
        'مستكشف الملفات',
        ['مستكشف الملفات', 'الملفات', 'file explorer']
      ),
      ('mspaint.exe', 'الرسام', ['الرسام', 'paint']),
      (
        'taskmgr.exe',
        'مدير المهام',
        ['مدير المهام', 'task manager', 'تاسك مانجر']
      ),
      ('winword.exe', 'Word', ['وورد', 'word']),
      ('excel.exe', 'Excel', ['اكسل', 'excel']),
      ('powerpnt.exe', 'PowerPoint', ['باوربوينت', 'powerpoint']),
      ('code.exe', 'VS Code', ['vs code', 'visual studio code', 'كود']),
    ];
    for (final app in apps) {
      if (_containsAny(message, app.$3)) return (app.$1, app.$2);
    }
    return null;
  }

  String _searchTerms(String raw) => raw
      .replaceAll(
        RegExp(
          r'(?:افتحلي|افتح|شغللي|شغل|دورلي|دور|ابحثلي|ابحث|جيبلي|هاتلي|هات|عن|على|في|أغاني|اغاني|أغنية|اغنيه|فيديو|موسيقى|سبوتيفاي|spotify|يوتيوب|youtube|جوجل|google)',
          caseSensitive: false,
        ),
        ' ',
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  @override
  void dispose() {
    _speech.cancel();
    if (!Platform.isWindows) _tts.stop();
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(
              _listening
                  ? Icons.graphic_eq_rounded
                  : Icons.record_voice_over_rounded,
              color: _listening ? const Color(0xFF66E4D5) : _accent,
              size: 20,
            ),
            const SizedBox(width: 7),
            const Expanded(
              child: Text('محادثة مع Nemo',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            ),
            IconButton(
              tooltip: 'الرجوع للشريط الصغير',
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
          Text(
              _listening
                  ? 'أنا سامعك دلوقتي — قولّي عايزني أعمل إيه.'
                  : !Platform.isWindows
                      ? 'قولّي طلبك أو اكتبه هنا.'
                      : _localAiStatus,
              textDirection: TextDirection.rtl,
              style: TextStyle(fontSize: 10, color: _muted, height: 1.7)),
          if (Platform.isWindows && !_localAiReady)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _busy ? null : _refreshLocalAiStatus,
                icon: const Icon(Icons.refresh_rounded, size: 14),
                label: const Text('فحص الذكاء المحلي',
                    style: TextStyle(fontSize: 10)),
              ),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: _input,
            textDirection: TextDirection.rtl,
            style: const TextStyle(fontSize: 12),
            decoration: InputDecoration(
              hintText: 'اكتب لـ Nemo...',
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
                          _autoListen = false;
                          await _speech.stop();
                          if (mounted) setState(() => _listening = false);
                        }
                      : () {
                          _autoListen = true;
                          _listen();
                        },
              icon: Icon(_listening ? Icons.mic : Icons.mic_none_rounded),
            ),
            IconButton.filledTonal(
              tooltip:
                  Platform.isWindows ? 'الرد مكتوب على الشاشة' : 'اقرأ الرد',
              onPressed:
                  _busy || Platform.isWindows ? null : () => _speak(_reply),
              icon: const Icon(Icons.volume_up_rounded),
            ),
          ]),
          const SizedBox(height: 7),
          Text(
              Platform.isWindows
                  ? 'الرد مكتوب على الشاشة؛ الاستماع الصوتي متاح. خدماتك تفتح في المتصفح.'
                  : 'الخدمات بتفتح في المتصفح؛ Nemo لا يربط حساباتك ولا يقرأ بياناتها.',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 9, color: _muted)),
        ],
      );
}

