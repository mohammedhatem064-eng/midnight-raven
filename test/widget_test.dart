import 'dart:ui' show Size;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:midnight_raven/main.dart';

void main() {
  testWidgets('Midnight Raven desktop pet renders and animates safely', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;

    await tester.pumpWidget(const MidnightRavenApp());
    expect(find.byType(RavenPet), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);

    // Exercise several animation frames and ensure the custom painter stays safe.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
