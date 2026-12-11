import 'package:flutter_test/flutter_test.dart';
import 'package:midnight_raven/assistant_panel.dart';

void main() {
  group('Arabic raven movement commands', () {
    test('recognizes a request to fly', () {
      expect(parseRavenMovementCommand('اطير يا غراب'), RavenMovementCommand.fly);
      expect(parseRavenMovementCommand('ابدأ الحركة'), RavenMovementCommand.fly);
    });

    test('recognizes a request to stop', () {
      expect(parseRavenMovementCommand('اقف مكاني'), RavenMovementCommand.stop);
      expect(parseRavenMovementCommand('خليك مكانك'), RavenMovementCommand.stop);
    });

    test('does not act on negative or unrelated requests', () {
      expect(parseRavenMovementCommand('مش عايزك تطير'), isNull);
      expect(parseRavenMovementCommand('أنا واقف مكاني'), isNull);
      expect(parseRavenMovementCommand('ما توقفش الحركة'), isNull);
      expect(parseRavenMovementCommand('دور على فيديو طبخ في يوتيوب'), isNull);
    });
  });
}
