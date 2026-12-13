import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:midnight_raven/main_mobile.dart';
import 'package:midnight_raven/raven_art.dart';

void main() {
  testWidgets('mobile companion keeps the raven small and explains sync state',
      (tester) async {
    await tester.pumpWidget(const MidnightRavenMobileApp());

    expect(find.text('Nemo'), findsOneWidget);
    expect(find.text('مزامنة الرسائل'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is NemoBotPainter,
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('غير مفعّلة بعد'),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.size == const Size(64, 64),
      ),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
  });
}

