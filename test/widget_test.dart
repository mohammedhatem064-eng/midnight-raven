import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:midnight_raven/main.dart';
import 'package:midnight_raven/raven_art.dart';

void main() {
  testWidgets('compact Nemo desktop HUD renders safely', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;

    await tester.pumpWidget(const MidnightRavenApp());
    expect(find.byType(RavenPet), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
    final bird = find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is NemoBotPainter);
    expect(bird, findsOneWidget);
    final painter = tester.widget<CustomPaint>(bird).painter as NemoBotPainter;

    expect(painter.shouldRepaint(const NemoBotPainter()), isFalse);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

