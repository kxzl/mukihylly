// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/widgets/coming_later.dart';

import 'motion_test_utils.dart';

void main() {
  test('every app route but the mug detail is a page turn', () {
    final Route<void>? route = AppRoutes.onGenerateRoute(
      const RouteSettings(name: AppRoutes.settings),
    );
    expect(route, isA<PageTurnRoute<void>>());
    // A book page turn: the page under it folds flat.
    expect(route, isA<BookTurnRoute<void>>());
    expect(
      AppRoutes.onUnknownRoute(const RouteSettings(name: '/nope')),
      isA<PageTurnRoute<void>>(),
    );
  });

  testWidgets('coming later shows a sticky note, not a snack bar', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      motionApp(
        home: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => showComingLater(context),
            child: const Text('tap'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('tap'));
    await tester.pump();
    await tester.pump(ms(220));
    expect(find.byType(StickyNoteToast), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text(Strings.comingLater), findsOneWidget);
    await tester.pump(ms(2200));
  });
}
