import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/ui/routes.dart';

import '../../helpers/bundled_fonts.dart';
import 'first_frame_test.dart' show open;

void main() {
  setUpAll(loadBundledFonts);

  final screens = {
    'Home': (AppRoutes.home, 0),
    'Shelf': (AppRoutes.shelf, 12),
    'Not yet owned': (AppRoutes.missing, 0),
    'Settings': (AppRoutes.settings, 0),
    'Scenery': (AppRoutes.scenery, 0),
    'Mug detail': (AppRoutes.mug('vd-1991-lantern'), 1),
    'Overview': (AppRoutes.overview, 3),
  };

  group('at rest the app draws no frames and runs no ticker', () {
    for (final entry in screens.entries) {
      testWidgets(entry.key, (tester) async {
        final (route, owned) = entry.value;
        await open(tester, route, owned: owned);
        // One-off timers (the glyph warm-up, the backup reminder, the warm
        // page of the book) may draw a frame each. The app must settle after
        // them, and a long wait on a settled app must stay quiet: nothing
        // polls, loops or ticks.
        Future<void> settle() async {
          var waited = 0;
          while ((tester.binding.transientCallbackCount > 0 ||
                  tester.binding.hasScheduledFrame) &&
              waited < 10000) {
            await tester.pump(const Duration(milliseconds: 500));
            waited += 500;
          }
        }

        // The one-off timers all fire in the first minute.
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(seconds: 5));
        }
        await settle();
        // Then four minutes in 5 s steps: not one frame, not one ticker.
        for (var i = 0; i < 48; i++) {
          await tester.pump(const Duration(seconds: 5));
          expect(
            tester.binding.hasScheduledFrame ||
                tester.binding.transientCallbackCount > 0,
            isFalse,
            reason: '${entry.key}: busy at rest, ${60 + i * 5} s in',
          );
        }
      });
    }
  });
}
