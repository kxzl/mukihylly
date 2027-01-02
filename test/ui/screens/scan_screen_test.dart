import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/camera_gateway.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/fake_mug_matcher.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/logic/subject_segmenter.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/screens/find_screen.dart';
import 'package:mukihylly/ui/screens/scanner_page.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/motion/sticky_note_toast.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/home_screen.dart';
import 'package:mukihylly/ui/widgets/add_mug.dart';
import 'package:mukihylly/ui/widgets/ghost_mug.dart';
import 'package:mukihylly/ui/widgets/toggle_mark.dart';

import '../../helpers/answers.dart';
import '../../helpers/fake_camera_gateway.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/fake_pipeline.dart';
import '../../helpers/fake_segmenter.dart';
import '../../helpers/fixture_catalog.dart';
import '../../helpers/wait_for.dart';

final Finder ghost = find.byType(GhostMug);
final Finder cameraDoor = find.byKey(const ValueKey('add-camera'));
final Finder listDoor = find.byKey(const ValueKey('add-list'));

/// Opens the scan screen the way a person does: the ghost mug at the end of
/// the shelf, then the camera door.
Future<void> openScan(WidgetTester tester) async {
  // Below the fold when a card stands over the empty shelf.
  await tester.ensureVisible(ghost);
  await tester.pumpAndSettle();
  await tester.tap(ghost);
  await tester.pumpAndSettle();
  await tester.tap(cameraDoor);
  await tester.pumpAndSettle();
}

final Finder shutter = find.byKey(const ValueKey('shutter'));
final Finder gallery = find.byKey(const ValueKey('scan-gallery'));
final Finder done = find.byKey(const ValueKey('scan-done'));
final Finder undo = find.byKey(const ValueKey('scan-undo'));
final Finder chip = find.byKey(const ValueKey('scan-undo-chip'));
final Finder sheet = find.byKey(const ValueKey('scan-sheet'));
final Finder none = find.byKey(const ValueKey('scan-none'));
final Finder count = find.byKey(const ValueKey('scan-count'));
Finder choice(String id) => find.byKey(ValueKey('scan-choice-$id'));

CollectionEntry owned({int duplicates = 0, String? photo}) => CollectionEntry(
  mark: Mark.owned,
  added: DateTime(2026, 12, 1),
  duplicates: duplicates,
  photo: photo,
  photoAt: photo == null ? null : 1,
);

CollectionEntry wished() =>
    CollectionEntry(mark: Mark.wishlist, added: DateTime(2026, 12, 1));

MatchResult sure(String id) => MatchResult(
  top: [
    MatchCandidate(id, 0.97),
    MatchCandidate(id == 'beta' ? 'delta' : 'beta', 0.5),
  ],
  autoAdd: true,
);

MatchResult unsure(List<String> ids) => MatchResult(
  top: [
    for (var i = 0; i < ids.length; i++) MatchCandidate(ids[i], 0.6 - i * 0.1),
  ],
  autoAdd: false,
);

/// A matcher that answers from a list, one answer per scan, and counts them.
class ScriptedMatcher implements MugMatcher {
  ScriptedMatcher(this.answers);

  final List<MatchResult> answers;
  int calls = 0;
  Uint8List? lastBytes;

  @override
  Future<MatchResult> match(Uint8List cutout) async {
    lastBytes = cutout;
    return answers[calls++ % answers.length];
  }

  @override
  Future<void> dispose() async {}
}

/// A segmenter Google Play is still fetching.
class _Fetching extends FakeSegmenter implements CheckableSegmenter {
  SegmenterState state = SegmenterState.downloading;

  @override
  Future<SegmenterState> check() async => state;
}

/// A session whose collection could not be read.
class _ReadOnlyCollection extends CollectionStore {
  _ReadOnlyCollection()
    : super(
        file: CollectionFile(() async => Directory.systemTemp),
        saveDelay: const Duration(days: 1),
      ) {
    addTearDown(dispose);
  }

  @override
  bool get readOnly => true;
}

class World {
  World(
    this.matcher, {
    Map<String, CollectionEntry>? entries,
    PhotoResult? result,
    FakeSegmenter? segmenter,
    bool readOnly = false,
  }) : docs = Directory.systemTemp.createTempSync('scan-docs'),
       store = readOnly
           ? (_ReadOnlyCollection()
               ..value = CollectionState(
                 settings: const AppSettings(),
                 loaded: true,
               ))
           : fakeCollection(
               entries: entries ?? {},
               settings: const AppSettings(),
             ) {
    photos = PhotoStore(docs);
    pipeline = FakePipeline(
      segmenter: segmenter,
      result: result ?? PhotoReady(tinyPng(), cutout: true),
    );
    services = CaptureServices(
      photos: photos,
      pipeline: pipeline,
      camera: () {
        final camera = FakeCameraGateway();
        cameras.add(camera);
        return camera;
      },
      pickPhoto: () async => picked,
      discardPhoto: (file) async => discarded.add(file.path),
    );
  }

  final MugMatcher? matcher;
  final Directory docs;
  final CollectionStore store;
  late final PhotoStore photos;
  late final FakePipeline pipeline;
  late final CaptureServices services;
  final List<FakeCameraGateway> cameras = [];

  /// What the gallery picker returns.
  File? picked;

  /// The picked photos the app said it is done with.
  final List<String> discarded = [];

  void dispose() => docs.deleteSync(recursive: true);

  bool photoFile(String id) => File('${docs.path}/photos/$id.png').existsSync();
}

Future<World> pumpScan(
  WidgetTester tester, {
  MugMatcher? matcher,
  Map<String, CollectionEntry>? entries,
  PhotoResult? result,
  FakeSegmenter? segmenter,
  bool openIt = true,
  bool readOnly = false,
}) async {
  final w = World(
    matcher,
    entries: entries,
    result: result,
    segmenter: segmenter,
    readOnly: readOnly,
  );
  addTearDown(w.dispose);
  _phone(tester);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: fixtureCatalog()),
      collection: w.store,
      capture: w.services,
      matcher: matcher,
    ),
  );
  await tester.pumpAndSettle();
  if (openIt) {
    await openScan(tester);
  }
  return w;
}

/// A portrait phone: the scan screen is locked to portrait.
void _phone(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(822, 1782)
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

/// Taps the shutter and waits for the scan to finish (real file work too).
Future<void> shoot(WidgetTester tester) async {
  await tester.tap(shutter);
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 30)),
  );
  await tester.pumpAndSettle();
}

/// Taps the first mug of the list of likely mugs, if the list is up.
Future<void> pickTop(WidgetTester tester) async {
  final rows = find.byWidgetPredicate(_isChoice);
  if (rows.evaluate().isEmpty) return;
  await tester.tap(rows.first);
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 30)),
  );
  await tester.pumpAndSettle();
}

/// Waits until the running count on the screen reads [n] (the add is done,
/// its photo saved) and the frame is drawn.
Future<void> waitCount(WidgetTester tester, int n) async {
  final count = find.text(Strings.scanCount(n));
  // A gallery photo may still be on its way to the list.
  await pumpUntil(
    tester,
    () =>
        count.evaluate().isNotEmpty ||
        find.byWidgetPredicate(_isChoice).evaluate().isNotEmpty,
    reason: 'the list or the count to read $n',
  );
  await pickTop(tester);
  await pumpUntil(
    tester,
    () => count.evaluate().isNotEmpty,
    reason: 'the count to read $n',
  );
  await tester.pump();
}

void main() {
  group('opening the scan screen', () {
    testWidgets('the ghost mug and the camera door open the camera', (
      tester,
    ) async {
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('alpha')]),
      );
      expect(w.cameras, hasLength(1));
      expect(shutter, findsOneWidget);
      expect(gallery, findsOneWidget);
      expect(find.text(Strings.scanHint), findsOneWidget);
      expect(count, findsNothing);
    });
  });

  group('the ghost mug', () {
    final choice = find.text(Strings.addChoiceTitle);

    testWidgets('offers the camera or the list, and the camera opens', (
      tester,
    ) async {
      await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('alpha')]),
        openIt: false,
      );
      await tester.tap(find.byType(GhostMug));
      await tester.pumpAndSettle();
      expect(choice, findsOneWidget);
      expect(cameraDoor, findsOneWidget);
      expect(listDoor, findsOneWidget);
      await tester.tap(cameraDoor);
      await tester.pumpAndSettle();
      expect(shutter, findsOneWidget);
    });

    testWidgets('the list door opens Find a mug', (tester) async {
      await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('alpha')]),
        openIt: false,
      );
      await tester.tap(find.byType(GhostMug));
      await tester.pumpAndSettle();
      await tester.tap(listDoor);
      await tester.pumpAndSettle();
      expect(shutter, findsNothing);
      expect(find.byType(FindScreen), findsOneWidget);
      expect(find.text('Alpha Mug'), findsOneWidget);
    });

    testWidgets('without a matcher the choice is the same, and the camera '
        'first says what it needs', (tester) async {
      await pumpScan(tester, openIt: false);
      await tester.tap(find.byType(GhostMug));
      await tester.pumpAndSettle();
      expect(cameraDoor, findsOneWidget);
      expect(listDoor, findsOneWidget);
      await tester.tap(cameraDoor);
      await tester.pumpAndSettle();
      expect(find.byType(ScannerPage), findsOneWidget);
      expect(shutter, findsNothing);
    });
  });

  group('a sure match', () {
    testWidgets('in a read-only session says why and adds nothing', (
      tester,
    ) async {
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('alpha')]),
        readOnly: true,
      );

      await shoot(tester);
      await pickTop(tester);
      await pumpUntil(
        tester,
        () => find.text(Strings.collectionReadOnly).evaluate().isNotEmpty,
        reason: 'the read-only text',
      );

      expect(w.store.value.entries, isEmpty);
      expect(chip, findsNothing);
      expect(count, findsNothing);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('adds the mug with the catalog picture, Undo and the count', (
      tester,
    ) async {
      final matcher = ScriptedMatcher([sure('alpha')]);
      final w = await pumpScan(tester, matcher: matcher);

      await shoot(tester);
      await waitCount(tester, 1);

      final entry = w.store.value.entryOf('alpha')!;
      expect(entry.mark, Mark.owned);
      // The catalog picture by default: no own photo is kept (owner,
      // 2026-12-19).
      expect(entry.photo, isNull);
      expect(w.photoFile('alpha'), isFalse);
      expect(matcher.calls, 1);
      expect(matcher.lastBytes, isNotNull);
      expect(chip, findsOneWidget);
      expect(find.text(Strings.scanAdded('Alpha Mug')), findsOneWidget);
      expect(find.text(Strings.scanCount(1)), findsOneWidget);
      // The top bar stays at the top and the shutter at the bottom.
      expect(tester.getTopLeft(done).dy, lessThan(100));
      expect(tester.getTopLeft(count).dy, lessThan(100));
      expect(tester.getBottomLeft(shutter).dy, greaterThan(800));
      // Ready for the next mug: the same camera, still open.
      expect(w.cameras, hasLength(1));
      expect(w.cameras.single.isOpen, isTrue);
      expect(sheet, findsNothing);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('Undo takes the mug and its photo away again', (tester) async {
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('alpha')]),
      );
      await shoot(tester);
      await waitCount(tester, 1);

      await tester.tap(undo);
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();

      expect(w.store.value.entryOf('alpha'), isNull);
      expect(chip, findsNothing);
      expect(count, findsNothing);
      // The Undo saves the collection (real file I/O, several steps) and only
      // then deletes the photo, so the test pumps while it waits.
      await pumpUntil(
        tester,
        () => !w.photoFile('alpha'),
        reason: 'the photo deleted',
      );
    });

    testWidgets('the chip has no clock while a screen reader is on', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await pumpScan(tester, matcher: ScriptedMatcher([sure('alpha')]));
      await shoot(tester);
      await waitCount(tester, 1);
      await tester.pump();
      await tester.pump(const Duration(hours: 1));
      expect(chip, findsOneWidget);
    });

    testWidgets('the chip goes after a few seconds', (tester) async {
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('alpha')]),
      );
      await shoot(tester);
      await waitCount(tester, 1);
      await tester.pump();
      expect(chip, findsOneWidget);

      await tester.pump(const Duration(seconds: 11));
      expect(chip, findsNothing);
      expect(w.store.value.isOwned('alpha'), isTrue);
      expect(find.text(Strings.scanCount(1)), findsOneWidget);
    });

    testWidgets('a second scan adds a second mug and counts two', (
      tester,
    ) async {
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('alpha'), sure('gamma')]),
      );
      await shoot(tester);
      await waitCount(tester, 1);
      await shoot(tester);
      await waitCount(tester, 2);
      await tester.pump();

      expect(find.text(Strings.scanCount(2)), findsOneWidget);
      expect(w.cameras, hasLength(1));
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('catalog data stays in the catalog: no value is copied', (
      tester,
    ) async {
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('gamma')]),
      );
      await shoot(tester);
      await waitCount(tester, 1);
      expect(w.store.value.entryOf('gamma')!.value, isNull);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('an unsure match', () {
    testWidgets('the list is announced to a screen reader', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpScan(
        tester,
        matcher: ScriptedMatcher([
          unsure(['beta', 'alpha']),
        ]),
      );
      await shoot(tester);

      expect(
        tester.getSemantics(find.text(Strings.scanWhich)),
        isSemantics(isHeader: true, isLiveRegion: true),
      );
      semantics.dispose();
    });

    testWidgets('lists the top mugs; a tap adds that one', (tester) async {
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([
          unsure(['beta', 'alpha', 'gamma', 'delta']),
        ]),
      );
      await shoot(tester);

      expect(sheet, findsOneWidget);
      expect(find.text(Strings.scanWhich), findsOneWidget);
      for (final id in ['beta', 'alpha', 'gamma', 'delta']) {
        expect(choice(id), findsOneWidget);
      }
      expect(find.text('Beta Mug'), findsOneWidget);
      expect(find.text('2010, Acorn'), findsOneWidget);
      expect(w.store.value.entries, isEmpty);
      // The hint pill gives way to the list.
      expect(find.byKey(const ValueKey('scan-hint')), findsNothing);
      expect(find.byKey(const ValueKey('scan-working')), findsNothing);

      await tester.tap(choice('alpha'));
      await tester.pump();
      await waitCount(tester, 1);
      await tester.pumpAndSettle();

      expect(w.store.value.isOwned('beta'), isFalse);
      expect(sheet, findsNothing);
      expect(find.text(Strings.scanCount(1)), findsOneWidget);
      expect(chip, findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('shows at most five', (tester) async {
      await pumpScan(
        tester,
        matcher: ScriptedMatcher([
          unsure(['alpha', 'beta', 'gamma', 'delta', 'extra-0', 'extra-1']),
        ]),
      );
      // Only the four mugs the fixture catalog has can show; the rest are
      // ignored, never an error.
      await shoot(tester);
      expect(find.byWidgetPredicate(_isChoice), findsNWidgets(4));
    });

    testWidgets('"None of these" adds nothing and is ready again', (
      tester,
    ) async {
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([
          unsure(['beta', 'alpha']),
        ]),
      );
      await shoot(tester);
      await tester.tap(none);
      await tester.pumpAndSettle();

      expect(sheet, findsNothing);
      expect(w.store.value.entries, isEmpty);
      expect(count, findsNothing);
      expect(find.text(Strings.scanHint), findsOneWidget);
      // The shutter works again.
      await shoot(tester);
      expect(sheet, findsOneWidget);
    });

    testWidgets('a tap on the dimmed screen is "None of these"', (
      tester,
    ) async {
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([
          unsure(['beta', 'alpha']),
        ]),
      );
      await shoot(tester);
      await tester.tapAt(const Offset(200, 330));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(w.store.value.entries, isEmpty);
    });

    testWidgets('a match with no known mug says so', (tester) async {
      await pumpScan(
        tester,
        matcher: ScriptedMatcher([const MatchResult(top: [], autoAdd: false)]),
      );
      await shoot(tester);
      expect(find.text(Strings.scanNoMatch), findsOneWidget);
      expect(sheet, findsNothing);
    });
  });

  group('a mug the user already owns', () {
    testWidgets('asks first; yes adds one more copy, Undo takes it back', (
      tester,
    ) async {
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('alpha')]),
        entries: {'alpha': owned(duplicates: 1, photo: 'photos/alpha.png')},
      );
      await shoot(tester);
      await pickTop(tester);

      expect(find.text(Strings.scanHaveTitle('Alpha Mug')), findsOneWidget);
      expectAnswers(
        tester,
        red: Strings.scanHaveYes,
        white: Strings.scanHaveNo,
        no: Strings.scanHaveNo,
      );
      expect(w.store.value.entryOf('alpha')!.duplicates, 1);
      // The hint pill gives way to the question.
      expect(find.byKey(const ValueKey('scan-hint')), findsNothing);
      expect(find.byKey(const ValueKey('scan-working')), findsNothing);

      await tester.tap(find.text(Strings.scanHaveYes));
      await tester.pumpAndSettle();
      await pumpUntil(
        tester,
        () => w.store.value.entryOf('alpha')!.duplicates == 2,
        reason: 'the copy',
      );
      await tester.pump();

      expect(find.text(Strings.scanCopyAdded('Alpha Mug')), findsOneWidget);
      // The user's own photo is kept: no new file was written.
      expect(w.photoFile('alpha'), isFalse);
      expect(w.store.value.entryOf('alpha')!.photo, 'photos/alpha.png');

      await tester.tap(undo);
      await tester.pumpAndSettle();
      expect(w.store.value.entryOf('alpha')!.duplicates, 1);
      expect(w.store.value.entryOf('alpha')!.photo, 'photos/alpha.png');
    });

    testWidgets('no adds nothing', (tester) async {
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('alpha')]),
        entries: {'alpha': owned()},
      );
      await shoot(tester);
      await pickTop(tester);
      await tester.tap(find.text(Strings.scanHaveNo));
      await tester.pumpAndSettle();

      expect(w.store.value.entryOf('alpha')!.duplicates, 0);
      expect(chip, findsNothing);
      expect(count, findsNothing);
      expect(w.photoFile('alpha'), isFalse);
    });

    testWidgets('a pick from the list asks too', (tester) async {
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([
          unsure(['alpha', 'beta']),
        ]),
        entries: {'alpha': owned()},
      );
      await shoot(tester);
      await tester.tap(choice('alpha'));
      await tester.pumpAndSettle();
      expect(find.text(Strings.scanHaveTitle('Alpha Mug')), findsOneWidget);
      await tester.tap(find.text(Strings.scanHaveYes));
      await tester.pumpAndSettle();
      await pumpUntil(
        tester,
        () => w.store.value.entryOf('alpha')!.duplicates == 1,
        reason: 'the copy',
      );
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('a wishlist mug', () {
    testWidgets('moves to owned, and Undo puts it back on the wishlist', (
      tester,
    ) async {
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('beta')]),
        entries: {'beta': wished()},
      );
      await shoot(tester);
      await waitCount(tester, 1);
      await tester.pump();

      // No question: it was not owned.
      expect(find.text(Strings.scanHaveBody), findsNothing);
      expect(w.store.value.entryOf('beta')!.mark, Mark.owned);
      expect(w.store.value.entryOf('beta')!.duplicates, 0);

      await tester.tap(undo);
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();

      final back = w.store.value.entryOf('beta')!;
      expect(back.mark, Mark.wishlist);
      expect(back.photo, isNull);
      expect(back.added, DateTime(2026, 12, 1));
      // The Undo saves the collection (real file I/O, several steps) and only
      // then deletes the photo, so the test pumps while it waits.
      await pumpUntil(
        tester,
        () => !w.photoFile('beta'),
        reason: 'the photo deleted',
      );
    });
  });

  group('when the picture cannot be made', () {
    testWidgets('a refused cut-out says so and adds nothing', (tester) async {
      final matcher = ScriptedMatcher([sure('alpha')]);
      final w = await pumpScan(
        tester,
        matcher: matcher,
        result: FakePipeline.refused(),
      );
      await shoot(tester);
      expect(find.text(Strings.scanRefused), findsOneWidget);
      expect(matcher.calls, 0);
      expect(w.store.value.entries, isEmpty);
    });

    testWidgets('a print card (no cut-out) is not matched', (tester) async {
      final matcher = ScriptedMatcher([sure('alpha')]);
      await pumpScan(tester, matcher: matcher, result: PhotoReady(tinyPng()));
      await shoot(tester);
      expect(find.text(Strings.scanRefused), findsOneWidget);
      expect(matcher.calls, 0);
    });

    testWidgets('a failed cut-out and a slow one have their words', (
      tester,
    ) async {
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('alpha')]),
        result: const PhotoFailed(),
      );
      await shoot(tester);
      expect(find.text(Strings.scanCutoutFailed), findsOneWidget);
      w.pipeline.result = const PhotoTimedOut();
      await shoot(tester);
      expect(find.text(Strings.scanSlow), findsOneWidget);
    });
  });

  group('a removed mug scanned again', () {
    CollectionEntry noted(Mark mark) => CollectionEntry(
      mark: mark,
      added: DateTime(2026, 12, 1),
      everOwned: mark == Mark.owned,
      duplicates: mark == Mark.owned ? 2 : 0,
      note: 'for mum',
      photo: mark == Mark.owned ? 'photos/alpha.png' : null,
      photoAt: mark == Mark.owned ? 1 : null,
    );

    /// Removes [ids] from the shelf page, as its menu does.
    Future<void> remove(WidgetTester tester, List<String> ids) async {
      for (final id in ids) {
        removeMark(tester.element(ghost), id);
        await tester.pumpAndSettle();
        final yes = find.text(Strings.photoRemoveConfirm);
        if (yes.evaluate().isNotEmpty) {
          await tester.tap(yes);
          await tester.pumpAndSettle();
        }
      }
    }

    /// Opens the camera as the shelf's own camera buttons do: the note can lie
    /// over the ghost mug.
    Future<void> camera(WidgetTester tester) async {
      unawaited(openCamera(tester.element(ghost)));
      await tester.pumpAndSettle();
      expect(shutter, findsOneWidget);
    }

    /// A shutter photo of [id], picked in the list. The removal's note lies
    /// over most of the list's first row: tapped just above the note.
    Future<void> scanWithNote(WidgetTester tester, String id) async {
      await shoot(tester);
      final row = tester.getRect(choice(id));
      await tester.tapAt(row.topCenter + const Offset(0, 6));
      await tester.pump();
      await waitCount(tester, 1);
      // The removal's note, if it is over, has sunk away.
      await tester.pumpAndSettle();
    }

    File ownPhoto(World w) => File('${w.docs.path}/photos/alpha.png')
      ..createSync(recursive: true)
      ..writeAsStringSync('mine');

    for (final mark in Mark.values) {
      testWidgets('while Undo is up gets the ${mark.name} entry back', (
        tester,
      ) async {
        final old = noted(mark);
        final w = await pumpScan(
          tester,
          matcher: ScriptedMatcher([sure('alpha')]),
          entries: {'alpha': old},
          openIt: false,
        );
        final photo = ownPhoto(w);
        await remove(tester, ['alpha']);
        await camera(tester);
        expect(find.text(Strings.undo), findsOneWidget);
        await scanWithNote(tester, 'alpha');

        // No "one more copy?": the mug comes back as it was, now owned.
        final back = w.store.value.entryOf('alpha')!;
        expect(back.mark, Mark.owned);
        expect(back.note, 'for mum');
        expect(back.duplicates, old.duplicates);
        if (mark == Mark.owned) {
          expect(back, old);
          expect(photo.readAsStringSync(), 'mine');
        }
        // The removal's own Undo is over.
        expect(find.text(Strings.undo), findsOneWidget);
        expect(undo, findsOneWidget);

        await tester.tap(undo);
        await tester.pumpAndSettle();
        expect(w.store.value.entryOf('alpha'), old);
        if (mark == Mark.owned) expect(photo.readAsStringSync(), 'mine');
        await tester.pump(const Duration(seconds: 11));
      });
    }

    testWidgets('another removal stays on offer', (tester) async {
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('alpha')]),
        entries: {'alpha': noted(Mark.owned), 'beta': owned()},
        openIt: false,
      );
      ownPhoto(w);
      await remove(tester, ['alpha', 'beta']);
      await camera(tester);
      await scanWithNote(tester, 'alpha');

      expect(w.store.value.entryOf('alpha'), noted(Mark.owned));
      expect(w.store.value.entryOf('beta'), isNull);
      // The note now offers beta only; the chip has its own Undo.
      await tester.tap(
        find.descendant(
          of: find.byType(StickyNoteToast),
          matching: find.text(Strings.undo),
        ),
      );
      await tester.pumpAndSettle();
      expect(w.store.value.entryOf('beta'), owned());
      expect(w.store.value.entryOf('alpha'), noted(Mark.owned));
      await tester.pump(const Duration(seconds: 11));
    });

    testWidgets('after Undo has gone is a new mug, without the note', (
      tester,
    ) async {
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('alpha')]),
        entries: {'alpha': noted(Mark.owned)},
        openIt: false,
      );
      await remove(tester, ['alpha']);
      await tester.pump(const Duration(seconds: 11));
      await tester.pumpAndSettle();
      await camera(tester);
      await shoot(tester);
      await waitCount(tester, 1);
      await tester.pump();

      final now = w.store.value.entryOf('alpha')!;
      expect(now.note, isNull);
      expect(now.duplicates, 0);
      await tester.tap(undo);
      await tester.pumpAndSettle();
      expect(w.store.value.entryOf('alpha'), isNull);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('the gallery', () {
    testWidgets('a photo picked while the camera gets ready is kept', (
      tester,
    ) async {
      final segmenter = _Fetching();
      final matcher = ScriptedMatcher([sure('delta')]);
      final w = await pumpScan(
        tester,
        matcher: matcher,
        segmenter: segmenter,
        result: const PhotoUnavailable(downloading: true),
      );
      w.picked = File('${w.docs.path}/from-gallery.jpg')
        ..writeAsBytesSync(tinyPng());
      await tester.tap(gallery);
      await tester.pump();
      await tester.pump();
      expect(find.text(Strings.scanPhotoWaits), findsOneWidget);
      expect(w.discarded, isEmpty, reason: 'still needed');

      segmenter.state = SegmenterState.ready;
      w.pipeline.result = PhotoReady(tinyPng(), cutout: true);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
      await waitCount(tester, 1);
      expect(w.pipeline.made, 2);
      expect(w.discarded, [w.picked!.path]);
      expect(find.text(Strings.scanPhotoWaits), findsNothing);
      await tester.pump(const Duration(seconds: 20));
    });

    testWidgets('a waiting photo is looked at when the cut-out cannot be had', (
      tester,
    ) async {
      final segmenter = _Fetching();
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('delta')]),
        segmenter: segmenter,
        result: const PhotoUnavailable(downloading: true),
      );
      w.picked = File('${w.docs.path}/from-gallery.jpg')
        ..writeAsBytesSync(tinyPng());
      await tester.tap(gallery);
      await tester.pump();
      await tester.pump();
      segmenter.state = SegmenterState.unavailable;
      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(w.pipeline.squares, [false]);
      expect(sheet, findsOneWidget);
      expect(w.discarded, [w.picked!.path]);
    });

    testWidgets('scans a picked photo like a shot, and keeps the file', (
      tester,
    ) async {
      final matcher = ScriptedMatcher([sure('delta')]);
      final w = await pumpScan(tester, matcher: matcher);
      final file = File('${w.docs.path}/from-gallery.jpg')
        ..writeAsBytesSync(tinyPng());
      w.picked = file;

      await tester.tap(gallery);
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
      await waitCount(tester, 1);
      await tester.pump();

      expect(w.pipeline.made, 1);
      expect(w.cameras.single.shots, 0);
      expect(file.existsSync(), isTrue);
      expect(w.discarded, [file.path]);
      expect(find.text(Strings.scanCount(1)), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a cancelled pick does nothing', (tester) async {
      final matcher = ScriptedMatcher([sure('delta')]);
      final w = await pumpScan(tester, matcher: matcher);
      await tester.tap(gallery);
      await tester.pumpAndSettle();
      expect(matcher.calls, 0);
      expect(w.pipeline.made, 0);
    });
  });

  group('Done', () {
    testWidgets('shows what was added, with copies and the count', (
      tester,
    ) async {
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('alpha'), sure('gamma')]),
      );
      await shoot(tester);
      await waitCount(tester, 1);
      await shoot(tester);
      await waitCount(tester, 2);
      await tester.pump();

      await tester.tap(done);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('scan-summary-count')), findsOneWidget);
      expect(find.text(Strings.scanCount(2)), findsOneWidget);
      expect(find.byKey(const ValueKey('scan-added-alpha')), findsOneWidget);
      expect(find.byKey(const ValueKey('scan-added-gamma')), findsOneWidget);
      expect(find.text('Gamma Mug'), findsOneWidget);
      // The camera was freed when the scan screen went.
      expect(w.cameras.single.isOpen, isFalse);

      await tester.tap(find.byKey(const ValueKey('scan-summary-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('scan-summary-count')), findsNothing);
    });

    testWidgets('Back to My mugs goes there also when the camera was opened '
        'from Find a mug', (tester) async {
      await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('alpha')]),
        openIt: false,
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushNamed(AppRoutes.find);
      await tester.pumpAndSettle();
      final camera = find.byKey(const ValueKey('find-camera'));
      // Nothing matches: the ways on stand right under the field.
      await tester.enterText(find.byType(TextField), 'zzzz');
      await tester.pumpAndSettle();
      await tester.ensureVisible(camera);
      await tester.pumpAndSettle();
      await tester.tap(camera);
      await tester.pumpAndSettle();
      await shoot(tester);
      await waitCount(tester, 1);
      await tester.tap(done);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('scan-summary-close')));
      await tester.pumpAndSettle();

      expect(find.byType(FindScreen, skipOffstage: false), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('with nothing added just closes', (tester) async {
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('alpha')]),
      );
      await tester.tap(done);
      await tester.pumpAndSettle();
      expect(shutter, findsNothing);
      expect(find.byKey(const ValueKey('scan-summary-count')), findsNothing);
      expect(w.cameras.single.isOpen, isFalse);
    });

    testWidgets('an undone add is not in the summary', (tester) async {
      await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('alpha'), sure('gamma')]),
      );
      await shoot(tester);
      await waitCount(tester, 1);
      await shoot(tester);
      await waitCount(tester, 2);
      await tester.pump();
      await tester.tap(undo);
      await tester.pumpAndSettle();
      await tester.tap(done);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('scan-added-alpha')), findsOneWidget);
      expect(find.byKey(const ValueKey('scan-added-gamma')), findsNothing);
      expect(find.text(Strings.scanCount(1)), findsOneWidget);
    });
  });

  group('the camera', () {
    testWidgets('a camera that will not open still allows the gallery', (
      tester,
    ) async {
      final matcher = ScriptedMatcher([sure('alpha')]);
      final w = World(matcher);
      addTearDown(w.dispose);
      _phone(tester);
      final broken = FakeCameraGateway(
        openFailure: const CameraGatewayException(
          CameraFailure.permissionDenied,
        ),
      );
      final services = CaptureServices(
        photos: w.photos,
        pipeline: w.pipeline,
        camera: () => broken,
        pickPhoto: () async => w.picked,
      );
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: fixtureCatalog()),
          collection: w.store,
          capture: services,
          matcher: matcher,
        ),
      );
      await tester.pumpAndSettle();
      await openScan(tester);

      expect(find.text(Strings.capturePermissionDenied), findsOneWidget);
      expect(gallery, findsOneWidget);
      // A button says what it does.
      expect(find.text(Strings.scanChoosePhoto), findsOneWidget);
      w.picked = File('${w.docs.path}/p.jpg')..writeAsBytesSync(tinyPng());
      await tester.tap(gallery);
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
      await waitCount(tester, 1);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('closing frees the camera and the segmenter', (tester) async {
      final w = await pumpScan(
        tester,
        matcher: ScriptedMatcher([sure('alpha')]),
      );
      expect((w.pipeline.segmenter as FakeSegmenter).warmUps, 1);
      await tester.tap(find.byTooltip(Strings.captureClose));
      await tester.pumpAndSettle();
      expect(w.cameras.single.isOpen, isFalse);
      expect((w.pipeline.segmenter as FakeSegmenter).releases, 1);
      expect(w.pipeline.bakeCancels, 1);
    });
  });

  group('the fake matcher', () {
    test('picks known mugs, five at most, and is not always sure', () async {
      final ids = [for (var i = 0; i < 20; i++) 'mug-$i'];
      final matcher = FakeMugMatcher(() => ids);
      final bytes = Uint8List.fromList(List.generate(2000, (i) => i % 251));
      final first = await matcher.match(bytes);
      final second = await matcher.match(bytes);
      final third = await matcher.match(bytes);

      for (final r in [first, second, third]) {
        expect(r.top, hasLength(5));
        expect(r.top.map((c) => c.mugId).toSet(), hasLength(5));
        expect(ids, containsAll(r.top.map((c) => c.mugId)));
        final scores = r.top.map((c) => c.score).toList();
        expect(scores, [...scores]..sort((a, b) => b.compareTo(a)));
      }
      expect(
        [first.autoAdd, second.autoAdd, third.autoAdd],
        [true, true, false],
      );
      expect(first.top.first.mugId, second.top.first.mugId);
    });

    test('an empty catalog gives no candidates', () async {
      final r = await FakeMugMatcher(() => const []).match(Uint8List(4));
      expect(r.top, isEmpty);
      expect(r.autoAdd, isFalse);
    });
  });
}

bool _isChoice(Widget w) =>
    w.key is ValueKey<String> &&
    (w.key! as ValueKey<String>).value.startsWith('scan-choice-');
