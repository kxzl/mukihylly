// Home's nav strip room reaches every note shown on Home, the treat note
// too (art pass 3, finding 10), and lists pad by the larger of the strip's
// and the scene front's room.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/scene/scene_diorama.dart';
import 'package:mukihylly/ui/scene/scene_front.dart';
import 'package:mukihylly/ui/widgets/page_insets.dart';
import 'package:mukihylly/ui/widgets/treat_message.dart';

import '../../helpers/fake_catalog.dart';

void main() {
  testWidgets('a note shown from the treat host on Home stands above the '
      'nav strip', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: fakeCollection(),
      ),
    );
    await tester.pumpAndSettle();
    final host = tester.element(find.byType(TreatMessageHost));
    expect(HomeNavInset.read(host), greaterThan(0));
    final note = StickyNoteToast.show(host, message: 'A new scene');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final strip = tester.getRect(find.byType(PencilNavStrip));
    final shown = tester.getRect(find.byType(StickyNoteToast));
    expect(shown.bottom, lessThanOrEqualTo(strip.top));
    note.dismiss();
    await tester.pumpAndSettle();
  });

  testWidgets('pageBottomInset is the larger of the two rooms, not the sum', (
    tester,
  ) async {
    final extent = SceneFrontExtent()..report(0, 120);
    addTearDown(extent.dispose);
    late double inset;
    await tester.pumpWidget(
      HomeNavInset(
        bottom: 80,
        child: SceneFrontInset(
          extent: extent,
          below: 10,
          child: Builder(
            builder: (context) {
              inset = pageBottomInset(context);
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    expect(inset, 110);
    extent.report(0, 50);
    await tester.pump();
    expect(inset, 80);
  });
}
