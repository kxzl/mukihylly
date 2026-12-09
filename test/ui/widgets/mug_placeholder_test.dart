// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/theme/app_theme.dart';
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
}
