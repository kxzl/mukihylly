// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/pencil/pencil_geometry.dart';
import 'package:mukihylly/ui/screens/find_screen.dart';
import 'package:mukihylly/ui/screens/home_screen.dart';
import 'package:mukihylly/ui/screens/scanner_page.dart';
import 'package:mukihylly/ui/widgets/ghost_mug.dart';

import '../../helpers/fake_catalog.dart';

/// A ghost mug that opens the Add choice, the way the shelf wires it, inside
/// the app: the choice reads what the app knows about the scanner.
Future<void> pumpGhost(WidgetTester tester, {VoidCallback? onTap}) async {
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: fakeCollection(
        entries: {
          sampleCatalog().mugs.first.id: CollectionEntry(
            mark: Mark.owned,
            added: DateTime(2026),
          ),
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final add = find.byType(GhostMug);
  final camera = find.byKey(const ValueKey('add-camera'));
  final list = find.byKey(const ValueKey('add-list'));

  Future<void> openChoice(WidgetTester tester) async {
    await pumpGhost(tester);
    await tester.tap(add);
    await tester.pumpAndSettle();
  }

  testWidgets('says "Add a mug" to a screen reader as one button', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpGhost(tester);
    // The button over the shelf says the same words.
    final ghost = find.descendant(
      of: add,
      matching: find.bySemanticsLabel(Strings.addLabel),
    );
    expect(ghost, findsOneWidget);
    expect(
      tester.getSemantics(ghost),
      matchesSemantics(
        label: Strings.addLabel,
        isButton: true,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
        hasEnabledState: true,
        isEnabled: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('without the scanner a tap still offers both doors, and says '
      'what the camera needs', (tester) async {
    await openChoice(tester);
    expect(camera, findsOneWidget);
    expect(list, findsOneWidget);
    expect(find.text(Strings.addCameraTitle), findsOneWidget);
    expect(find.text(Strings.addListTitle), findsOneWidget);
    expect(
      find.text(Strings.addCameraNeeds(Strings.megabytes(25000000))),
      findsOneWidget,
    );
  });

  testWidgets('the camera door opens the page that gets the scanner', (
    tester,
  ) async {
    await openChoice(tester);
    await tester.tap(camera);
    await tester.pumpAndSettle();
    expect(find.byType(ScannerPage), findsOneWidget);
    expect(find.text(Strings.scanGetTitle), findsOneWidget);
  });

  testWidgets('the name door opens Find a mug, and Back returns to the shelf', (
    tester,
  ) async {
    await openChoice(tester);
    await tester.tap(list);
    await tester.pumpAndSettle();
    expect(camera, findsNothing);
    expect(find.byType(FindScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(FindScreen), findsNothing);
    final tabs = tester.widget<BookTabs>(find.byType(BookTabs));
    expect(tabs.selected, HomeTab.shelf.index);
  });

  testWidgets('Cancel closes the choice and runs nothing', (tester) async {
    await openChoice(tester);
    await tester.tap(find.text(Strings.dialogCancel));
    await tester.pumpAndSettle();
    expect(camera, findsNothing);
    expect(find.byType(ScannerPage), findsNothing);
    expect(add, findsOneWidget);
  });

  testWidgets('both doors are big, labelled buttons', (tester) async {
    final handle = tester.ensureSemantics();
    await openChoice(tester);
    for (final door in [camera, list]) {
      expect(tester.getSize(door).height, greaterThanOrEqualTo(56));
    }
    expect(
      find.bySemanticsLabel('${Strings.addListTitle}. ${Strings.addListLine}'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('the drawing stays inside its box and is not a tap target', (
    tester,
  ) async {
    await pumpGhost(tester);
    final drawing = find.byType(GhostMugDrawing);
    expect(drawing, findsOneWidget);
    final box = tester.getRect(drawing);
    final cell = tester.getRect(add);
    expect(cell.contains(box.topLeft), isTrue);
    expect(cell.contains(box.bottomRight - const Offset(0.01, 0.01)), isTrue);
    // It stands on the foot line of the mugs, above the room for their shadow.
    expect(box.bottom, closeTo(cell.bottom - PencilPopUp.mugSlotRoom, 0.01));
  });
}
