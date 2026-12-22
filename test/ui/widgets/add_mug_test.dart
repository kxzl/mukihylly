// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil_geometry.dart';
import 'package:mukihylly/ui/widgets/add_mug.dart';
import 'package:mukihylly/ui/widgets/ghost_mug.dart';

/// A ghost mug that opens the Add choice, the way the shelf wires it.
Future<void> pumpGhost(
  WidgetTester tester, {
  VoidCallback? onCamera,
  required VoidCallback onList,
}) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 110,
          child: Builder(
            builder: (context) => GhostMug(
              size: 100,
              onTap: () => onCamera == null
                  ? onList()
                  : showAddMugChoice(
                      context,
                      onCamera: onCamera,
                      onList: onList,
                    ),
            ),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  final add = find.byType(GhostMug);
  final camera = find.byKey(const ValueKey('add-camera'));
  final list = find.byKey(const ValueKey('add-list'));

  testWidgets('says "Add a mug" to a screen reader as one button', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpGhost(tester, onList: () {});
    expect(find.bySemanticsLabel(Strings.addLabel), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel(Strings.addLabel)),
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
    // The whole cell takes the tap: as wide as the parent and as high as a
    // shelf mug.
    expect(tester.getSize(add), const Size(110, 100));
    handle.dispose();
  });

  testWidgets('without a camera a tap goes straight to the list', (
    tester,
  ) async {
    var lists = 0;
    await pumpGhost(tester, onList: () => lists++);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(lists, 1);
    expect(find.text(Strings.addChoiceTitle), findsNothing);
  });

  testWidgets('with a camera a tap offers both doors', (tester) async {
    var cameras = 0;
    var lists = 0;
    await pumpGhost(tester, onCamera: () => cameras++, onList: () => lists++);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text(Strings.addChoiceTitle), findsOneWidget);
    expect(find.text(Strings.addCameraTitle), findsOneWidget);
    expect(find.text(Strings.addListTitle), findsOneWidget);
    // Nothing ran yet.
    expect(cameras + lists, 0);

    await tester.tap(camera);
    await tester.pumpAndSettle();
    expect(cameras, 1);
    expect(lists, 0);
    expect(find.text(Strings.addChoiceTitle), findsNothing);
  });

  testWidgets('the list door runs the list', (tester) async {
    var cameras = 0;
    var lists = 0;
    await pumpGhost(tester, onCamera: () => cameras++, onList: () => lists++);
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.tap(list);
    await tester.pumpAndSettle();
    expect(lists, 1);
    expect(cameras, 0);
  });

  testWidgets('Cancel closes the choice and runs nothing', (tester) async {
    var ran = 0;
    await pumpGhost(tester, onCamera: () => ran++, onList: () => ran++);
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.dialogCancel));
    await tester.pumpAndSettle();
    expect(ran, 0);
    expect(find.text(Strings.addChoiceTitle), findsNothing);
  });

  testWidgets('both doors are big, labelled buttons', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpGhost(tester, onCamera: () {}, onList: () {});
    await tester.tap(add);
    await tester.pumpAndSettle();
    for (final door in [camera, list]) {
      expect(tester.getSize(door).height, greaterThanOrEqualTo(48));
    }
    expect(
      find.bySemanticsLabel(
        '${Strings.addCameraTitle}. ${Strings.addCameraLine}',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('the drawing stays inside its box and is not a tap target', (
    tester,
  ) async {
    await pumpGhost(tester, onList: () {});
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
