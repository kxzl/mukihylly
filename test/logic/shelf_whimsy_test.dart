import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/shelf_whimsy.dart';
import 'package:mukihylly/models/app_settings.dart';

void main() {
  group('ShelfSeason.of', () {
    test('dresses the shelf by the month, none in summer or March', () {
      final byMonth = [
        for (var m = 1; m <= 12; m++) ShelfSeason.of(DateTime(2026, m, 15)),
      ];
      expect(byMonth, [
        ShelfSeason.snow, // Jan
        ShelfSeason.snow, // Feb
        null, // Mar
        ShelfSeason.anemones, // Apr
        ShelfSeason.anemones, // May
        null, // Jun
        null, // Jul
        null, // Aug
        ShelfSeason.leaves, // Sep
        ShelfSeason.leaves, // Oct
        ShelfSeason.leaves, // Nov
        ShelfSeason.snow, // Dec
      ]);
    });
  });

  group('plantLeavesFor', () {
    test('a sprout, a leaf per ten mugs, a flower at a hundred', () {
      expect(plantLeavesFor(0), 0);
      expect(plantLeavesFor(1), 0);
      expect(plantLeavesFor(9), 0);
      expect(plantLeavesFor(10), 1);
      expect(plantLeavesFor(39), 3);
      expect(plantLeavesFor(99), 9);
      expect(plantLeavesFor(100), 10);
      expect(plantLeavesFor(480), 10);
    });
  });

  group('squirrelDue', () {
    final today = DateTime(2026, 12, 21, 18);

    test('comes for a mug of today or yesterday on a first visit', () {
      expect(
        squirrelDue(
          added: DateTime(2026, 12, 21),
          lastVisit: null,
          today: today,
        ),
        isTrue,
      );
      expect(
        squirrelDue(
          added: DateTime(2026, 12, 20),
          lastVisit: null,
          today: today,
        ),
        isTrue,
      );
    });

    test('does not come for an older mug: a restore or a new app version', () {
      expect(
        squirrelDue(
          added: DateTime(2026, 12, 19),
          lastVisit: null,
          today: today,
        ),
        isFalse,
      );
    });

    test('comes once a day, and only for a mug added after the last visit', () {
      // Visited today: the mug of today was greeted or must wait.
      expect(
        squirrelDue(
          added: DateTime(2026, 12, 21),
          lastVisit: DateTime(2026, 12, 21),
          today: today,
        ),
        isFalse,
      );
      // Visited yesterday, a mug came today: a new visit.
      expect(
        squirrelDue(
          added: DateTime(2026, 12, 21),
          lastVisit: DateTime(2026, 12, 20),
          today: today,
        ),
        isTrue,
      );
      // The mug of yesterday was the reason for yesterday's visit.
      expect(
        squirrelDue(
          added: DateTime(2026, 12, 20),
          lastVisit: DateTime(2026, 12, 20),
          today: today,
        ),
        isFalse,
      );
    });

    test('never for a mug from the future', () {
      expect(
        squirrelDue(
          added: DateTime(2026, 12, 22),
          lastVisit: null,
          today: today,
        ),
        isFalse,
      );
    });
  });

  group('settings', () {
    test('keep the plant and the squirrel visit', () {
      final settings = const AppSettings().copyWith(
        plantLeaves: 4,
        squirrelVisit: DateTime(2026, 12, 21, 9),
      );
      final json = settings.toJson();
      expect(json['plantLeaves'], 4);
      expect(json['squirrelVisit'], '2026-12-21');
      final back = AppSettings.fromJson(json);
      expect(back.plantLeaves, 4);
      expect(back.squirrelVisit, DateTime(2026, 12, 21));
    });

    test('read bad or missing values as the defaults', () {
      final back = AppSettings.fromJson({
        'plantLeaves': 'x',
        'squirrelVisit': 5,
      });
      expect(back.plantLeaves, 0);
      expect(back.squirrelVisit, isNull);
      expect(AppSettings.fromJson({'plantLeaves': 99}).plantLeaves, 10);
      expect(AppSettings.fromJson(null).plantLeaves, 0);
    });
  });
}
