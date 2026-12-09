// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/catalog_scope.dart';
import 'package:mukihylly/ui/collection_scope.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/widgets/mug_picture.dart';

import '../../helpers/fake_catalog.dart';

Mug _mug(String id, String? series) => Mug(id: id, name: id, series: series);

void main() {
  group('placeholder colour by series (decision O)', () {
    test('mugs of one series share a slot; the slot is stable', () {
      final a = _mug('a-1', 'Valley Days');
      final b = _mug('b-2', 'Valley Days');
      final c = _mug('c-3', ' valley days ');
      expect(MugPicture.seriesSlot(a), MugPicture.seriesSlot(b));
      expect(MugPicture.seriesSlot(a), MugPicture.seriesSlot(c));
      expect(
        MugPicture.seriesSlot(a),
        inInclusiveRange(0, MugPicture.placeholderColorCount - 1),
      );
    });

    test('the sample series get different colours', () {
      final slots = {
        for (final s in sampleCatalog().mugs.map((m) => m.series).nonNulls)
          s: MugPicture.seriesSlot(_mug('x', s)),
      };
      expect(slots.values.toSet().length, slots.length, reason: '$slots');
    });

    test('a mug with no series is coloured by its id', () {
      expect(
        MugPicture.seriesSlot(_mug('ng-2024-owl', null)),
        MugPicture.seriesSlot(_mug('ng-2024-owl', '')),
      );
    });

    test('neighbours on a plank never share a colour: the second steps on', () {
      final plank = [
        _mug('a', 'Sea Breeze'),
        _mug('b', 'Sea Breeze'),
        _mug('c', 'Sea Breeze'),
        _mug('d', 'Winter Lights'),
      ];
      final slots = MugPicture.placeholderSlots(plank);
      final base = MugPicture.seriesSlot(plank.first);
      expect(slots[0], base);
      expect(slots[1], (base + 1) % MugPicture.placeholderColorCount);
      expect(slots[2], base, reason: 'only the one before counts');
      for (var i = 1; i < slots.length; i++) {
        expect(slots[i], isNot(slots[i - 1]), reason: 'mug $i');
      }
      expect(MugPicture.placeholderSlots(const []), isEmpty);
    });

    test('the colours are the six mug papers of the theme', () {
      final c = PencilStyle.dark.colors;
      expect(MugPicture.placeholderColors(c), hasLength(6));
      expect(MugPicture.placeholderColors(c).toSet(), c.series.toSet());
    });

    testWidgets('MugPicture draws the placeholder in its slot colour', (
      tester,
    ) async {
      final mug = _mug('zz-1', 'Sea Breeze');
      final own = MugPicture.seriesSlot(mug);
      final stepped = (own + 1) % MugPicture.placeholderColorCount;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: CollectionScope(
            store: fakeCollection(),
            child: Row(
              children: [
                MugPicture(mug: mug, size: 48, pencilPlaceholder: true),
                MugPicture(
                  mug: mug,
                  size: 48,
                  pencilPlaceholder: true,
                  placeholderSlot: stepped,
                ),
              ],
            ),
          ),
        ),
      );
      final colors = MugPicture.placeholderColors(PencilStyle.light.colors);
      final mugs = tester
          .widgetList<PencilMug>(find.byType(PencilMug))
          .toList();
      expect(mugs[0].color, colors[own]);
      expect(mugs[1].color, colors[stepped]);
    });
  });

  group('pattern step (owner decision P)', () {
    final catalog = sampleCatalog();

    test('the mugs of one series take plain, band, dots, stripe in name '
        'order, so neighbours of a series differ by pattern', () {
      final bySeries = <String, List<Mug>>{};
      for (final mug in catalog.mugs) {
        if (mug.series != null) (bySeries[mug.series!] ??= []).add(mug);
      }
      for (final MapEntry(key: series, value: mugs) in bySeries.entries) {
        mugs.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
        final patterns = [
          for (final m in mugs) MugPicture.patternOf(m, catalog),
        ];
        expect(
          patterns,
          PencilMugPattern.values.take(patterns.length).toList(),
          reason: series,
        );
      }
    });

    test('five mugs of one series: the fifth starts again, neighbours '
        'still differ', () {
      final five = Catalog(
        version: 1,
        mugs: [
          for (var i = 0; i < 5; i++) Mug(id: 'm$i', name: 'M $i', series: 'S'),
        ],
      );
      final patterns = [
        for (final m in five.mugs) MugPicture.patternOf(m, five),
      ];
      expect(patterns.last, PencilMugPattern.plain);
      for (var i = 1; i < patterns.length; i++) {
        expect(patterns[i], isNot(patterns[i - 1]));
      }
    });

    test('a mug looks the same everywhere: its pattern depends only on the '
        'mug and the catalog, not on the list it stands in', () {
      final mug = catalog.mugs[1];
      final a = MugPicture.patternOf(mug, catalog);
      final b = MugPicture.patternOf(
        Mug(id: mug.id, name: mug.name, series: mug.series),
        catalog,
      );
      expect(a, b);
    });

    test('no series or no catalog: the pattern its id hashes to', () {
      final loose = _mug('ng-2024-owl', null);
      expect(
        MugPicture.patternOf(loose, catalog),
        MugPicture.patternOf(loose, null),
      );
      expect(
        PencilMugPattern.values,
        contains(MugPicture.patternOf(loose, null)),
      );
    });

    testWidgets('MugPicture reads the catalog itself: callers pass no id or '
        'seed', (tester) async {
      final mugs = catalog.mugs
          .where((m) => m.series == catalog.mugs.first.series)
          .toList();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: CatalogScope(
            repository: fakeRepository(catalog: catalog),
            child: CollectionScope(
              store: fakeCollection(),
              child: Row(
                children: [
                  for (final m in mugs)
                    MugPicture(mug: m, size: 48, pencilPlaceholder: true),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final drawn = tester.widgetList<PencilMug>(find.byType(PencilMug));
      expect(
        [for (final m in drawn) m.pattern],
        [for (final m in mugs) MugPicture.patternOf(m, catalog)],
      );
      expect(
        [for (final m in drawn) m.shape],
        [for (final m in mugs) MugPicture.shapeOf(m)],
      );
      final colors = MugPicture.placeholderColors(PencilStyle.light.colors);
      expect(drawn.map((m) => m.color).toSet(), {
        colors[MugPicture.seriesSlot(mugs.first)],
      }, reason: 'one series, one colour');
    });
  });
}
