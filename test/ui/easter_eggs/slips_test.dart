// The "On this day" slip and the rubber stamp on the Owned slip.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/owned_since.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/catalog_scope.dart';
import 'package:mukihylly/ui/collection_scope.dart';
import 'package:mukihylly/ui/motion/flipbook_flick.dart';
import 'package:mukihylly/ui/motion/motion_specs.dart';
import 'package:mukihylly/ui/motion/sticky_note_toast.dart';
import 'package:mukihylly/ui/widgets/anniversary_host.dart';
import 'package:mukihylly/ui/widgets/toggle_mark.dart';

import '../../helpers/fake_catalog.dart';
import '../../helpers/fixture_catalog.dart';

CollectionEntry owned(
  DateTime added, {
  OwnedSince since = const OwnedSince.app(),
  Mark mark = Mark.owned,
}) => CollectionEntry(mark: mark, added: added, since: since);

/// Lets a slip stay its time and sink back.
Future<void> drain(WidgetTester tester) async {
  // Frames in between: the hold starts when the slip has risen.
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(seconds: 3));
  }
  await tester.pumpAndSettle();
}

void main() {
  group('On this day slip', () {
    final catalog = sampleCatalog();
    final kettle = catalog.mugs.firstWhere((m) => m.id == 'vd-1998-kettle');

    setUp(() {
      AnniversaryHost.enabled = true;
      AnniversaryHost.now = () => DateTime(2026, 12, 20, 9, 30);
      AnniversaryHost.reset();
    });
    tearDown(() {
      AnniversaryHost.enabled = null;
      AnniversaryHost.now = DateTime.now;
      AnniversaryHost.reset();
    });

    Future<void> open(
      WidgetTester tester,
      Map<String, CollectionEntry> entries, {
      bool reduced = false,
    }) async {
      tester.view
        ..physicalSize = const Size(400, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: catalog),
          collection: fakeCollection(
            entries: entries,
            settings: AppSettings(
              motion: reduced ? MotionSetting.reduced : MotionSetting.system,
            ),
          ),
        ),
      );
      await tester.pump(
        AnniversaryHost.delay + const Duration(milliseconds: 400),
      );
    }

    final slip = Strings.anniversaryMug(3, 'Kettle on the Stove');

    testWidgets('an exact owned-since day names the mug and its years', (
      tester,
    ) async {
      expect(kettle.localName, 'Kettle on the Stove');
      await open(tester, {
        kettle.id: owned(
          DateTime(2026, 1, 1),
          since: OwnedSince.exact(DateTime(2023, 12, 20)),
        ),
      });
      expect(find.text(slip), findsOneWidget);
      expect(slip, contains('3 years ago today'));
      await drain(tester);
      expect(find.text(slip), findsNothing, reason: 'it sinks back');
    });

    testWidgets('a mug never edited falls back to the day it was added', (
      tester,
    ) async {
      await open(tester, {kettle.id: owned(DateTime(2024, 12, 20))});
      expect(
        find.text(Strings.anniversaryMug(2, kettle.localName)),
        findsOneWidget,
      );
      await drain(tester);
    });

    testWidgets('one year says "A year ago", several mugs say how many', (
      tester,
    ) async {
      await open(tester, {
        'vd-1998-kettle': owned(DateTime(2025, 12, 20)),
        'sb-2005-lighthouse': owned(DateTime(2025, 12, 20)),
      });
      expect(find.text(Strings.anniversaryGroup(1, 2)), findsOneWidget);
      expect(Strings.anniversaryGroup(1, 2), startsWith('A year ago today'));
      await drain(tester);
    });

    for (final (name, entries) in <(String, Map<String, CollectionEntry>)>[
      (
        'a year only',
        {
          kettleId: owned(
            DateTime(2023, 12, 20),
            since: const OwnedSince.inYear(2023),
          ),
        },
      ),
      (
        'an unknown date',
        {
          kettleId: owned(
            DateTime(2023, 12, 20),
            since: const OwnedSince.unknown(),
          ),
        },
      ),
      ('today itself', {kettleId: owned(DateTime(2026, 12, 20))}),
      ('another day', {kettleId: owned(DateTime(2023, 12, 21))}),
      (
        'a wishlist mug',
        {kettleId: owned(DateTime(2023, 12, 20), mark: Mark.wishlist)},
      ),
    ]) {
      testWidgets('$name shows no slip', (tester) async {
        await open(tester, entries);
        await drain(tester);
        expect(find.byType(StickyNoteToast), findsNothing);
        expect(find.textContaining(RegExp('years? ago today')), findsNothing);
      });
    }

    testWidgets('it comes once a day, not again when Home is opened again', (
      tester,
    ) async {
      final entries = {kettleId: owned(DateTime(2023, 12, 20))};
      await open(tester, entries);
      expect(find.text(slip), findsOneWidget);
      await drain(tester);
      await tester.pumpWidget(const SizedBox());
      await open(tester, entries);
      expect(find.text(slip), findsNothing);
      await drain(tester);
    });

    testWidgets('it changes nothing in the collection', (tester) async {
      final entries = {kettleId: owned(DateTime(2023, 12, 20))};
      final store = fakeCollection(entries: entries);
      tester.view
        ..physicalSize = const Size(400, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: catalog),
          collection: store,
        ),
      );
      await tester.pump(
        AnniversaryHost.delay + const Duration(milliseconds: 400),
      );
      await drain(tester);
      expect(store.value.entries, entries);
      // The slip writes nothing.
      expect(store.value.settings, const AppSettings());
    });

    testWidgets('reduced motion: the same slip, faded in', (tester) async {
      await open(tester, {
        kettleId: owned(DateTime(2023, 12, 20)),
      }, reduced: true);
      expect(find.text(slip), findsOneWidget);
      await drain(tester);
    });
  });

  group('rubber stamp', () {
    CollectionStore withOwned(int n) => fakeCollection(
      entries: {
        for (var i = 0; i < n; i++) 'mug-$i': owned(DateTime(2026, 1, 1)),
      },
    );

    Future<void> pump(
      WidgetTester tester,
      CollectionStore store, {
      bool reduced = false,
      bool flick = false,
    }) async {
      final Widget buttons = Builder(
        builder: (context) => Column(
          children: [
            for (final id in ['new-1', 'new-2'])
              TextButton(
                key: ValueKey(id),
                onPressed: () => toggleMark(context, id, Mark.owned),
                child: Text(id),
              ),
          ],
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
            child: child!,
          ),
          home: CollectionScope(
            store: store,
            child: Scaffold(
              body: flick ? FlipbookFlick(child: buttons) : buttons,
            ),
          ),
        ),
      );
    }

    Future<void> mark(WidgetTester tester, String id) async {
      await tester.tap(find.byKey(ValueKey(id)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('the 25th mug gets "No. 25" on its slip and the milestone is '
        'kept in the settings', (tester) async {
      final store = withOwned(24);
      await pump(tester, store);
      await mark(tester, 'new-1');
      expect(find.text(Strings.toastOwned), findsOneWidget);
      expect(find.text('No. 25'), findsOneWidget);
      expect(store.value.settings.stampedMilestone, 25);
      await drain(tester);
    });

    testWidgets('a mark the list does not have is not counted', (tester) async {
      final store = fakeCollection(
        entries: {
          for (var i = 0; i < 23; i++) 'extra-$i': owned(DateTime(2026, 1, 1)),
          'gone-from-catalog': owned(DateTime(2026, 1, 1)),
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: CatalogScope(
            repository: fakeRepository(catalog: fixtureCatalog(extra: 30)),
            child: CollectionScope(
              store: store,
              child: Scaffold(
                body: Builder(
                  builder: (context) => Column(
                    children: [
                      for (final id in ['extra-23', 'extra-24'])
                        TextButton(
                          key: ValueKey(id),
                          onPressed: () => toggleMark(context, id, Mark.owned),
                          child: Text(id),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await mark(tester, 'extra-23');
      expect(find.text('No. 25'), findsNothing);
      expect(store.value.settings.stampedMilestone, 0);
      await drain(tester);
      await mark(tester, 'extra-24');
      expect(find.text('No. 25'), findsOneWidget);
      expect(store.value.settings.stampedMilestone, 25);
      await drain(tester);
    });

    testWidgets('the page riffles once (the flipbook flick) as the stamp '
        'shows, and not for a mug that is no milestone', (tester) async {
      bool riffles() => tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .any((p) => p.foregroundPainter is FlickPainter);
      final store = withOwned(24);
      await pump(tester, store, flick: true);
      await tester.tap(find.byKey(const ValueKey('new-1')));
      await tester.pump();
      await tester.pump();
      expect(riffles(), isTrue);
      await tester.pump(const Duration(milliseconds: 400));
      expect(riffles(), isFalse, reason: 'once, no loop');
      await tester.tap(find.byKey(const ValueKey('new-2')));
      await tester.pump();
      await tester.pump();
      expect(riffles(), isFalse, reason: '26 is no milestone');
      await drain(tester);
    });

    testWidgets('a number that is no milestone stamps nothing', (tester) async {
      final store = withOwned(25);
      await pump(tester, store);
      await mark(tester, 'new-1');
      expect(find.text(Strings.toastOwned), findsOneWidget);
      expect(find.textContaining('No.'), findsNothing);
      expect(store.value.settings.stampedMilestone, 0);
      await drain(tester);
    });

    testWidgets('the 24th does not either', (tester) async {
      final store = withOwned(23);
      await pump(tester, store);
      await mark(tester, 'new-1');
      expect(find.textContaining('No.'), findsNothing);
      await drain(tester);
    });

    testWidgets('un-marking and marking again never stamps twice', (
      tester,
    ) async {
      final store = withOwned(24);
      await pump(tester, store);
      await mark(tester, 'new-1');
      expect(find.text('No. 25'), findsOneWidget);
      await drain(tester);
      // Off the shelf (back to 24) and on again (25).
      await mark(tester, 'new-1');
      expect(store.value.ownedCount, 24);
      await drain(tester);
      await mark(tester, 'new-1');
      expect(store.value.ownedCount, 25);
      expect(find.text(Strings.toastOwned), findsOneWidget);
      expect(find.text('No. 25'), findsNothing);
      expect(store.value.settings.stampedMilestone, 25);
      await drain(tester);
    });

    testWidgets('the next milestone stamps again', (tester) async {
      final store = fakeCollection(
        entries: {
          for (var i = 0; i < 49; i++) 'mug-$i': owned(DateTime(2026, 1, 1)),
        },
        settings: const AppSettings(stampedMilestone: 25),
      );
      await pump(tester, store);
      await mark(tester, 'new-1');
      expect(find.text('No. 50'), findsOneWidget);
      expect(store.value.settings.stampedMilestone, 50);
      await drain(tester);
    });

    testWidgets('it thumps down: bigger and tilted first, then at rest', (
      tester,
    ) async {
      final store = withOwned(24);
      await pump(tester, store);
      await tester.tap(find.byKey(const ValueKey('new-1')));
      await tester.pump();
      // The slip rises first (220 ms), then the stamp comes down (180 ms).
      await tester.pump(const Duration(milliseconds: 100));
      final stamp = tester.widget<RubberStamp>(find.byType(RubberStamp));
      expect(stamp.thump, isNotNull);
      expect(stamp.thump!.value, 0);
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pump(const Duration(milliseconds: 60));
      expect(stamp.thump!.value, inExclusiveRange(0, 1));
      await tester.pump(const Duration(milliseconds: 200));
      expect(stamp.thump!.value, 1);
      expect(
        MotionSpecs.stampThump,
        lessThan(const Duration(milliseconds: 300)),
      );
      await drain(tester);
    });

    testWidgets('reduced motion: the stamp is there with the slip, no thump', (
      tester,
    ) async {
      final store = withOwned(24);
      await pump(tester, store, reduced: true);
      await mark(tester, 'new-1');
      expect(find.text('No. 25'), findsOneWidget);
      expect(
        tester.widget<RubberStamp>(find.byType(RubberStamp)).thump,
        isNull,
      );
      await drain(tester);
    });

    testWidgets('the slip with a stamp stays long enough to see it', (
      tester,
    ) async {
      final store = withOwned(24);
      await pump(tester, store);
      await mark(tester, 'new-1');
      await tester.pump(const Duration(milliseconds: 1500));
      expect(find.text('No. 25'), findsOneWidget);
      await drain(tester);
      expect(find.text('No. 25'), findsNothing);
    });
  });
}

const kettleId = 'vd-1998-kettle';
