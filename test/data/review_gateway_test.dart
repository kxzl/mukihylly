import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/review_gateway.dart';

/// A phone without Google Play: the store's rating prompt fails in silence.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dev.britannio.in_app_review');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  for (final available in [true, false, null]) {
    test(
      'isAvailable $available, and asking fails: nothing is thrown',
      () async {
        final calls = <String>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          if (call.method == 'isAvailable' && available != null) {
            return available;
          }
          throw PlatformException(
            code: 'error',
            message: 'Play Store not found',
          );
        });
        await const StoreReviewGateway().requestReview();
        expect(calls, ['isAvailable', if (available == true) 'requestReview']);
      },
    );
  }

  test('no plugin at all: nothing is thrown', () async {
    await const StoreReviewGateway().requestReview();
  });
}
