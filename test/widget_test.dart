import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:midnight_raven/main.dart';
import 'package:midnight_raven/raven_art.dart';

void main() {
  testWidgets('Midnight Raven desktop pet renders and animates safely',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;

    await tester.pumpWidget(const MidnightRavenApp());
    expect(find.byType(RavenPet), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
    final bird = find.byWidgetPredicate((widget) =>
        widget is CustomPaint && widget.painter is RavenPerchedPainter);
    expect(bird, findsOneWidget);
    final firstFrame =
        tester.widget<CustomPaint>(bird).painter as RavenPerchedPainter;

    // The head and eye should visibly change while the raven stays on its perch.
    await tester.pump(const Duration(milliseconds: 400));
    final nextFrame =
        tester.widget<CustomPaint>(bird).painter as RavenPerchedPainter;
    expect(nextFrame.breath, isNot(firstFrame.breath));
    expect(nextFrame.gaze, isNot(firstFrame.gaze));
    expect(nextFrame.headTurn, isNot(firstFrame.headTurn));
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

