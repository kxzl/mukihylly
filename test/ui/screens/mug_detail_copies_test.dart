import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/ui/widgets/copies_tower.dart';

import '../../helpers/fake_catalog.dart';
import 'mug_detail_screen_test.dart' show entry, more, pumpDetail;

void main() {
  testWidgets('the plus button stays the same button when the tower comes', (
    tester,
  ) async {
    await pumpDetail(
      tester,
      'alpha',
      store: fakeCollection(
        entries: {'alpha': entry(Mark.owned, duplicates: 1)},
      ),
    );
    await tester.ensureVisible(more);
    await tester.pump();
    final before = tester.element(more);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.byType(CopiesTower), findsOneWidget);
    expect(identical(tester.element(more), before), isTrue);
  });
}
