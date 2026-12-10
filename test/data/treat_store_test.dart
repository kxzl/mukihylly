import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/review_gateway.dart';
import 'package:mukihylly/data/treat_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/screens/settings/scenes.dart';

import '../helpers/fake_catalog.dart';
import '../helpers/fake_review_gateway.dart';

Map<String, CollectionEntry> mugs(int count, Mark mark) => {
  for (var i = 0; i < count; i++)
    'mug-$i': CollectionEntry(mark: mark, added: DateTime(2026, 12, 1)),
};

class Rig {
  Rig({
    AppSettings settings = const AppSettings(),
    Map<String, CollectionEntry>? entries,
  }) : collection = fakeCollection(settings: settings, entries: entries ?? {}),
       clock = DateTime(2026, 12, 1, 12);

  final CollectionStore collection;
  final reviews = FakeReviewGateway();
  DateTime clock;

  late final TreatStore treat = TreatStore(
    collection: collection,
    reviews: reviews,
    now: () => clock,
  );

  AppSettings get settings => collection.value.settings;

  /// A later start of the app: a new treat store on the same saved data.
  TreatStore restart() =>
      TreatStore(collection: collection, reviews: reviews, now: () => clock);
}

void main() {
  final treatScene = treatScenes.first;
  final treatIds = [for (final s in treatScenes) s.id];

  group('the rule', () {
    test('the first run date is stored once, from the clock', () async {
      final rig = Rig();
      await rig.treat.start();
      expect(rig.settings.firstRun, DateTime(2026, 12, 1));

      rig.clock = DateTime(2026, 12, 5);
      await rig.restart().start();
      expect(rig.settings.firstRun, DateTime(2026, 12, 1));
    });

    test('13 days and 9 owned mugs do not unlock', () async {
      final rig = Rig(entries: mugs(9, Mark.owned));
      await rig.treat.start();
      rig.clock = DateTime(2026, 12, 14);
      rig.collection.mark('another', Mark.wishlist);

      expect(rig.settings.treatUnlocked, isFalse);
      expect(rig.settings.unlockedScenes, isEmpty);
      expect(rig.treat.messageDue, isFalse);
    });

    test('14 days alone unlock, at the next start', () async {
      final rig = Rig();
      await rig.treat.start();
      rig.clock = DateTime(2026, 12, 15);
      await rig.restart().start();

      expect(rig.settings.treatUnlocked, isTrue);
      expect(rig.settings.unlockedScenes, treatIds);
      expect(rig.treat.messageDue, isTrue);
    });

    test('10 owned mugs alone unlock at once', () async {
      final rig = Rig(entries: mugs(9, Mark.owned));
      await rig.treat.start();
      expect(rig.settings.treatUnlocked, isFalse);

      rig.collection.mark('tenth', Mark.owned);

      expect(rig.settings.treatUnlocked, isTrue);
      expect(rig.settings.unlockedScenes, treatIds);
    });

    test('10 wishlist mugs do not unlock', () async {
      final rig = Rig(entries: mugs(10, Mark.wishlist));
      await rig.treat.start();

      expect(rig.settings.treatUnlocked, isFalse);
      expect(rig.treat.progress.ownedMugs, 0);
    });

    test('it stays unlocked when mugs are removed', () async {
      final rig = Rig(entries: mugs(10, Mark.owned));
      await rig.treat.start();
      rig.collection.unmark('mug-0');

      expect(rig.settings.treatUnlocked, isTrue);
      for (final scene in treatScenes) {
        expect(scene.isAvailable(rig.settings.unlockedScenes), isTrue);
      }
    });

    test('all three treat scenes unlock together, tip scenes stay locked', () {
      expect(treatScenes.map((s) => s.id), [
        'pencil-midsummer-night',
        'pencil-bonfire-shore',
        'pencil-midsummer-meadow',
      ]);
      expect(treatIds, hasLength(3));
      for (final scene in tipScenes) {
        expect(scene.isAvailable(treatIds), isFalse, reason: scene.id);
      }
    });

    test('the scene is offered only after the unlock', () async {
      final rig = Rig();
      await rig.treat.start();
      expect(treatScene.isAvailable(rig.settings.unlockedScenes), isFalse);
    });

    test('it is independent of the tips', () async {
      final rig = Rig(
        settings: const AppSettings(
          ownedTips: ['tip_small'],
          unlockedScenes: ['ink-northern-lights'],
        ),
        entries: mugs(10, Mark.owned),
      );
      await rig.treat.start();

      expect(rig.settings.unlockedScenes, ['ink-northern-lights', ...treatIds]);
      expect(rig.settings.ownedTips, ['tip_small']);
    });
  });

  group('the message', () {
    test(
      'is due once after the unlock, and not again after it was shown',
      () async {
        final rig = Rig(entries: mugs(10, Mark.owned));
        await rig.treat.start();
        expect(rig.treat.messageDue, isTrue);

        rig.treat.markMessageShown();

        expect(rig.treat.messageDue, isFalse);
        await rig.restart().start();
        expect(rig.restart().messageDue, isFalse);
      },
    );
  });

  group('the rating request', () {
    test(
      'not in the session of the unlock, and not before the message',
      () async {
        final rig = Rig(entries: mugs(10, Mark.owned));
        await rig.treat.start();
        expect(rig.reviews.requests, 0);

        // A start where the unlock happened but the message was never shown.
        await rig.restart().start();
        expect(rig.reviews.requests, 0);
        expect(rig.settings.reviewAsked, isFalse);
      },
    );

    test('once, on the start after the message was shown', () async {
      final rig = Rig(entries: mugs(10, Mark.owned));
      await rig.treat.start();
      rig.treat.markMessageShown();
      expect(rig.reviews.requests, 0);

      await rig.restart().start();
      expect(rig.reviews.requests, 1);
      expect(rig.settings.reviewAsked, isTrue);
    });

    test('never twice, however often the app starts', () async {
      final rig = Rig(entries: mugs(10, Mark.owned));
      await rig.treat.start();
      rig.treat.markMessageShown();
      for (var i = 0; i < 4; i++) {
        await rig.restart().start();
      }

      expect(rig.reviews.requests, 1);
    });

    test('start is idempotent within one run', () async {
      final rig = Rig(
        settings: AppSettings(
          firstRun: DateTime(2026, 12, 1),
          treatUnlocked: true,
          treatMessageShown: true,
        ),
      );
      await rig.treat.start();
      await rig.treat.start();

      expect(rig.reviews.requests, 1);
    });

    test('a user with no unlock is never asked', () async {
      final rig = Rig();
      for (var i = 0; i < 3; i++) {
        await rig.restart().start();
      }
      expect(rig.reviews.requests, 0);
    });
  });

  group('saved settings', () {
    test('the treat fields survive a round trip', () {
      final settings = AppSettings(
        firstRun: DateTime(2026, 12, 8),
        treatUnlocked: true,
        treatMessageShown: true,
        reviewAsked: true,
      );
      final back = AppSettings.fromJson(settings.toJson());
      expect(back, settings);
      expect(settings.toJson()['firstRun'], '2026-12-08');
    });

    test('old files and bad values give the defaults', () {
      final s = AppSettings.fromJson({'firstRun': 'x', 'treatUnlocked': 'yes'});
      expect(s.firstRun, isNull);
      expect(s.treatUnlocked, isFalse);
      expect(s.reviewAsked, isFalse);
    });
  });

  group('the text', () {
    test('the progress line gives the rule and the numbers', () {
      expect(
        Strings.treatProgress(
          mugs: 4,
          mugsNeeded: 10,
          daysLeft: 9,
          daysNeeded: 14,
        ),
        'Add 10 mugs or wait 14 days to unlock scenes: 4 of 10 mugs, '
        '9 days left',
      );
      expect(
        Strings.treatProgress(
          mugs: 0,
          mugsNeeded: 10,
          daysLeft: 1,
          daysNeeded: 14,
        ),
        contains('1 day left'),
      );
    });

    test('the unlock message and the progress never mention ratings', () {
      final shown = [
        Strings.treatReady('Midsummer Night, Bonfire Shore'),
        for (final left in [14, 9, 1])
          Strings.treatProgress(
            mugs: 3,
            mugsNeeded: 10,
            daysLeft: left,
            daysNeeded: 14,
          ),
        Strings.sceneryLockedHint,
      ];
      final banned = RegExp(r'rat(e|ing)|review|star', caseSensitive: false);
      for (final text in shown) {
        expect(banned.hasMatch(text), isFalse, reason: text);
      }
      expect(Strings.treatReady('X'), contains('Find them in Settings'));
    });
  });

  test('only the treat code and the start-up know the review gateway', () {
    const allowed = {
      'lib/data/review_gateway.dart',
      'lib/data/treat_store.dart',
      'lib/main.dart',
    };
    final readers = <String>{};
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final text = file.readAsStringSync();
      if (text.contains('requestReview') ||
          text.contains('review_gateway.dart')) {
        readers.add(file.path);
      }
    }
    // The support screen and the tips code are not among them.
    expect(readers.difference(allowed), isEmpty);
  });

  test('the no-review gateway does nothing', () async {
    await const NoReviewGateway().requestReview();
    expect(StoreReviewGateway.forThisPhone(), isA<NoReviewGateway>());
  });
}
