import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/ui/motion/full_motion.dart';

import '../../helpers/fake_catalog.dart';

/// The test binding with the app's [FullMotion].
class _Binding extends AutomatedTestWidgetsFlutterBinding with FullMotion {}

void main() {
  _Binding();
  tearDown(() => FullMotion.force = false);

  for (final (motion, cut) in [
    (MotionSetting.full, false),
    (MotionSetting.system, true),
    (MotionSetting.reduced, true),
  ]) {
    testWidgets('Remove animations on, Motion ${motion.name}', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final store = fakeCollection(settings: AppSettings(motion: motion));
      addTearDown(store.dispose);
      await tester.pumpWidget(
        MukihyllyApp(repository: fakeRepository(), collection: store),
      );
      await tester.pumpAndSettle();

      final clock = AnimationController(
        vsync: tester,
        duration: const Duration(milliseconds: 700),
      );
      addTearDown(clock.dispose);
      clock.forward();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(clock.isCompleted, cut);
      await tester.pumpAndSettle();
    });
  }
}
