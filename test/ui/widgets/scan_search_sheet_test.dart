// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/catalog_scope.dart';
import 'package:mukihylly/ui/collection_scope.dart';
import 'package:mukihylly/ui/screens/scan_lists.dart';

import '../../helpers/fake_catalog.dart';
import '../../helpers/fixture_catalog.dart';

void main() {
  testWidgets('the search works without a camera page around it', (
    tester,
  ) async {
    final picked = <Mug>[];
    var closed = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: CollectionScope(
          store: fakeCollection(),
          child: CatalogScope(
            repository: fakeRepository(catalog: fixtureCatalog()),
            child: Scaffold(
              body: ScanSearchSheet(
                onPick: picked.add,
                onClose: () => closed++,
              ),
            ),
          ),
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const ValueKey('scan-search-field')),
      'gamma',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('scan-search-alpha')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('scan-search-gamma')));
    await tester.tap(find.byKey(const ValueKey('scan-search-back')));
    expect(picked.map((m) => m.id), ['gamma']);
    expect(closed, 1);
  });
}
