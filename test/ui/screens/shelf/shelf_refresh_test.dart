import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/catalog_repository.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';

import '../../../helpers/fake_catalog.dart';

void main() {
  testWidgets('a refreshed catalog with the same ids reaches the shelf', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = fakeRepository(catalog: sampleCatalog());
    await tester.pumpWidget(
      MukihyllyApp(
        repository: repository,
        collection: fakeCollection(
          entries: {
            'vd-1998-kettle': CollectionEntry(
              mark: Mark.owned,
              added: DateTime(2026),
            ),
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Kettle on the Stove'), findsOneWidget);

    final json = File('assets/catalog/sample.json').readAsStringSync();
    repository.value = CatalogState(
      catalog: Catalog.fromJson(
        jsonDecode(json.replaceAll('Kettle on the Stove', 'Kettle, new name'))
            as Map<String, dynamic>,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Kettle, new name'), findsOneWidget);
    expect(find.text('Kettle on the Stove'), findsNothing);
  });
}
