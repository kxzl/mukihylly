// When the saved mugs could not be read, no page says which mugs are missing.
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/overview/overview_tiles.dart';

import '../../helpers/fake_catalog.dart';

/// A session whose saved mugs could not be read.
class _LockedStore extends CollectionStore {
  _LockedStore()
    : super(file: CollectionFile(() async => Directory.systemTemp));

  @override
  bool get readOnly => true;
}

void main() {
  for (final route in [
    AppRoutes.find,
    AppRoutes.missing,
    AppRoutes.overview,
    AppRoutes.mug(sampleCatalog().mugs.first.id),
  ]) {
    testWidgets('$route says the mugs could not be read', (tester) async {
      tester.view
        ..physicalSize = const Size(400, 1600)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = _LockedStore()..value = const CollectionState(loaded: true);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: store,
        ),
      );
      tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(route);
      await tester.pumpAndSettle();

      // The mug page says nothing either way; its buttons say why.
      expect(
        find.text(Strings.collectionLocked(moveFailed: false)),
        route.startsWith(AppRoutes.mug('')) ? findsNothing : findsOneWidget,
      );
      expect(find.text(Strings.youDoNotHaveIt), findsNothing);
      expect(find.text(Strings.notHaveMug), findsNothing);
      expect(find.byType(OverviewTiles), findsNothing);
      expect(find.byType(SeriesRow), findsNothing);
    });
  }
}
