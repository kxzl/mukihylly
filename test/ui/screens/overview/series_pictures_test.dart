import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/pack_image_provider.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/overview/series_plank.dart';
import 'package:mukihylly/ui/widgets/missing_mug.dart';
import 'package:mukihylly/ui/widgets/mug_image.dart';

import '../../../helpers/fake_catalog.dart';
import '../../../helpers/fake_pack.dart';
import '../../../helpers/wait_for.dart';

/// A series of four mugs; the first three name a pack picture, the last none.
Catalog series() => Catalog.fromJson({
  'version': 1,
  'mugs': [
    for (var i = 0; i < 4; i++)
      {
        'id': 'm$i',
        'name': 'Mug 000$i',
        'year': 2000 + i,
        'series': 'Lights',
        if (i < 3) 'image': 'm$i.webp',
      },
  ],
});

void main() {
  late Directory temp;
  late PackProbe probe;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('series_pictures');
    probe = PackProbe(temp);
  });
  tearDown(() {
    probe.dispose();
    temp.deleteSync(recursive: true);
  });

  Future<void> pumpOverview(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(360, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await writePack(temp, [0, 1, 2], cutouts: {0, 1, 2});
      probe.install();
      await waitFor(() => probe.images.active, reason: 'the pack to open');
    });
    final store = fakeCollection(
      entries: {
        'm0': CollectionEntry(mark: Mark.owned, added: DateTime(2026, 12, 1)),
        'm3': CollectionEntry(mark: Mark.owned, added: DateTime(2026, 12, 1)),
      },
    );
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: series()),
        collection: store,
        refresh: probe.refresh,
        imagePack: probe.pack,
        images: probe.images,
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushReplacementNamed(AppRoutes.overview);
    await tester.pumpAndSettle();
    await settleImages(tester);
  }

  testWidgets('a series row shows the pack pictures at 76 dp', (tester) async {
    await pumpOverview(tester);
    final names = [
      for (final image in tester.widgetList<DecoratedBox>(
        find.byType(DecoratedBox),
      ))
        if (image.decoration case BoxDecoration(
          image: DecorationImage(
            image: ResizeImage(imageProvider: PackImageProvider p),
          ),
        ))
          p.name,
      // A missing mug is pale in its dashed line.
      for (final image in tester.widgetList<Image>(find.byType(Image)))
        if (image.image case ResizeImage(imageProvider: PackImageProvider p))
          p.name,
    ];
    expect(names.toSet(), {'m0.webp', 'm1.webp', 'm2.webp'});
    expect(find.byType(MissingMug), findsNWidgets(2));
    for (final picture in tester.widgetList<MugImage>(find.byType(MugImage))) {
      expect(picture.size, SeriesRow.mugSize);
    }
    expect(SeriesRow.mugSize, 76);
  });

  testWidgets('a mug with no picture keeps the pencil mug', (tester) async {
    await pumpOverview(tester);
    // Only the fourth mug has no picture: one pencil mug on the plank.
    final row = find.byType(SeriesRow);
    expect(
      find.descendant(of: row, matching: find.byType(PencilMug)),
      findsOneWidget,
    );
  });
}
