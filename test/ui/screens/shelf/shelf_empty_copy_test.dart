import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';

import '../../../helpers/fake_catalog.dart';
import '../../../helpers/fixture_catalog.dart';

void main() {
  testWidgets('the empty shelf also offers to bring a copy back, quietly', (
    tester,
  ) async {
    var picks = 0;
    final store = fakeCollection();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: fixtureCatalog()),
        collection: store,
        backup: BackupService(
          store: store,
          documents: () async => Directory.systemTemp,
          temp: () async => Directory.systemTemp,
          pickFile: () async {
            picks++;
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final button = find.byKey(const ValueKey('empty-bring-back'));
    expect(tester.widget<PencilButton>(button).label, Strings.importTitle);
    expect(tester.widget<PencilButton>(button).primary, isFalse);
    expect(
      tester.getTopLeft(button).dy,
      greaterThan(
        tester.getTopLeft(find.byKey(const ValueKey('empty-name'))).dy,
      ),
    );
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(picks, 1);
  });
}
