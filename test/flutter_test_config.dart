import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `CLEAR_LOOK=1 flutter test test/ui` runs the tests on a phone that asks for
/// high contrast: the app then shows its Clear look. Without it nothing here
/// happens.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  if (Platform.environment['CLEAR_LOOK'] == '1') {
    setUp(
      () =>
          TestWidgetsFlutterBinding.ensureInitialized()
              .platformDispatcher
              .accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
            highContrast: true,
          ),
    );
  }
  await testMain();
}
