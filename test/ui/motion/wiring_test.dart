// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/routes.dart';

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
}
