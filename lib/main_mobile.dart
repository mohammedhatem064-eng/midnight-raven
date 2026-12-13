import 'package:material_ui/material_ui.dart';
import 'package:midnight_raven/raven_art.dart';

void main() => runApp(const MidnightRavenMobileApp());

class MidnightRavenMobileApp extends StatelessWidget {
  const MidnightRavenMobileApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Nemo',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFFD6D6D6),
            brightness: Brightness.dark,
            surface: const Color(0xFF151515),
          ),
          scaffoldBackgroundColor: const Color(0xFF080808),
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

class _MobileHomePageState extends State<MobileHomePage> {
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Nemo'),
          centerTitle: false,
          backgroundColor: Colors.transparent,
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              const Center(
                child: CustomPaint(
                  size: Size(64, 64),
                  painter: NemoBotPainter(),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Nemo رفيقك الصغير',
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

