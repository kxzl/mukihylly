import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/data/camera_gateway.dart';
import 'package:mukihylly/data/catalog_images.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/capture_diagnostics.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/data/photo_encoder.dart';
import 'package:mukihylly/data/photo_janitor.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/logic/png_encoder.dart';
import 'package:mukihylly/logic/rgba_image.dart';
import 'package:mukihylly/logic/subject_segmenter.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/theme/photo_canvas.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/collection_scope.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/mug_detail_screen.dart';
import 'package:mukihylly/ui/screens/settings/printed_panel.dart';
import 'package:mukihylly/ui/widgets/mug_image.dart';
import 'package:mukihylly/ui/widgets/mug_picture.dart';

import '../../helpers/answers.dart';
import '../../helpers/one_picture.dart';
import '../../helpers/fake_camera_gateway.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/fake_pipeline.dart';
import '../../helpers/fake_segmenter.dart';
import '../../helpers/fixture_catalog.dart';
import '../../helpers/generated_mug.dart';

final Finder add = find.byKey(const ValueKey('photo-add'));
final Finder remove = find.byKey(const ValueKey('photo-remove'));
final Finder keep = find.byKey(const ValueKey('photo-keep'));
final Finder retake = find.byKey(const ValueKey('photo-retake'));
final Finder asIs = find.byKey(const ValueKey('photo-as-is'));
final Finder shutter = find.byKey(const ValueKey('shutter'));

/// A mug cutout that a style C bake accepts.
RgbaImage _goodMug() => GeneratedMug(
  canvasWidth: 400,
  canvasHeight: 400,
  left: 60,
  top: 50,
  bodyWidth: 200,
  bodyHeight: 260,
).build();

/// A mug cutout that runs over the frame: the bake refuses it.
RgbaImage _touchingFrame() => GeneratedMug(
  canvasWidth: 400,
  canvasHeight: 400,
  left: 0,
  top: 20,
  bodyWidth: 300,
  bodyHeight: 330,
).build();

CollectionEntry owned() =>
    CollectionEntry(mark: Mark.owned, added: DateTime(2026, 12, 1));

/// A camera that writes its picture file only when a shot is taken, as a real
/// camera does.
class _ShotCamera extends FakeCameraGateway {
  _ShotCamera(this.file, this.shotFiles) : super(photoPath: file.path);

  final File file;
  final List<File> shotFiles;

  @override
  Future<String> takePicture() async {
    file.writeAsBytesSync(tinyPng());
    shotFiles.add(file);
    return super.takePicture();
  }
}

/// One test's world: a temp documents folder, a folder for camera files, and
/// fakes for the camera, the segmenter and the pipeline.
/// A collection file that notes whether the photo file still existed at each
/// write, and can be made to fail.
class _SpyFile extends CollectionFile {
  _SpyFile(super.documents);

  Directory? photosRoot;
  bool failing = false;

  /// For each write: the text, and whether `photos/alpha.png` was there.
  final List<(String, bool)> writes = [];

  @override
  Future<void> write(String text) async {
    if (failing) throw const FileSystemException('disk full');
    writes.add((
      text,
      File('${photosRoot!.path}/photos/alpha.png').existsSync(),
    ));
    await super.write(text);
  }
}

class World {
  World({
    PhotoPipeline? pipeline,
    Map<String, CollectionEntry>? entries,
    this.diagnostics,
    CollectionStore? store,
    PhotoEncoder? encoder,
    Future<File?> Function()? pickPhoto,
    CameraFailure? openFailure,
  }) : docs = Directory.systemTemp.createTempSync('docs'),
       cameraDir = Directory.systemTemp.createTempSync('camera'),
       store = store ?? fakeCollection(entries: entries ?? {'alpha': owned()}) {
    photos = PhotoStore(docs, encoder: encoder);
    this.pipeline = pipeline ?? FakePipeline();
    services = CaptureServices(
      photos: photos,
      pipeline: this.pipeline,
      camera: () {
        final camera = _ShotCamera(
          File('${cameraDir.path}/shot-${cameras.length}.jpg'),
          shots,
        );
        if (openFailure != null) {
          camera.openFailure = CameraGatewayException(openFailure);
        }
        cameras.add(camera);
        return camera;
      },
      diagnostics: diagnostics,
      pickPhoto: pickPhoto ?? () async => null,
      // Only notes it: a picked file that goes was deleted directly.
      discardPhoto: (file) async => discarded.add(file.path),
    );
  }

  final List<String> discarded = [];

  final CaptureDiagnostics? diagnostics;
  final Directory docs;
  final Directory cameraDir;
  final CollectionStore store;
  late final PhotoStore photos;
  late final PhotoPipeline pipeline;
  late final CaptureServices services;
  final List<FakeCameraGateway> cameras = [];
  final List<File> shots = [];

  void dispose() {
    docs.deleteSync(recursive: true);
    cameraDir.deleteSync(recursive: true);
  }

  /// Files left in the documents folder (all of them), by relative path.
  List<String> savedFiles() => docs.existsSync()
      ? [
          for (final e in docs.listSync(recursive: true))
            if (e is File) e.path.substring(docs.path.length + 1),
        ]
      : [];
}

Future<World> pumpDetail(
  WidgetTester tester,
  String id, {
  World? world,
  bool withServices = true,
  CatalogImages? images,
}) async {
  final w = world ?? World();
  addTearDown(w.dispose);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: fixtureCatalog()),
      collection: w.store,
      capture: withServices ? w.services : null,
      images: images,
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushReplacementNamed(AppRoutes.mug(id));
  await tester.pumpAndSettle();
  // The photo buttons are below the facts of an owned mug.
  if (add.evaluate().isNotEmpty) {
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
  }
  return w;
}

/// Taps "Add my photo" and the shutter, ending on whatever the flow shows.
Future<void> takePhoto(WidgetTester tester) async {
  await tester.ensureVisible(add);
  await tester.pumpAndSettle();
  await tester.tap(add);
  await tester.pumpAndSettle();
  await tester.tap(shutter);
  await tester.pumpAndSettle();
}

/// Lets real async work (isolates, codecs) finish in a widget test: polls in
/// real time until [until] shows, for at most 20 seconds.
Future<void> settleReal(WidgetTester tester, Finder until) async {
  final clock = Stopwatch()..start();
  while (until.evaluate().isEmpty) {
    if (clock.elapsed > const Duration(seconds: 20)) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

/// Waits in real time until [done], for file work that fake async cannot run,
/// then pumps once.
Future<void> realUntil(
  WidgetTester tester,
  bool Function() done,
  String reason,
) async {
  // A chain of awaits (a save, then a delete) continues in the fake zone, so
  // the test pumps between short real waits.
  final clock = Stopwatch()..start();
  while (!done()) {
    if (clock.elapsed > const Duration(seconds: 20)) {
      throw TestFailure('Timed out after 20 s waiting for $reason.');
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await tester.pump();
  }
  await tester.pump();
}

/// Taps Keep and waits until the flow has saved the file and closed, and has
/// deleted the camera files.
Future<void> keepIt(WidgetTester tester, World world) async {
  await tester.tap(keep);
  await settleReal(tester, add);
  await realUntil(
    tester,
    () => world.shots.every((f) => !f.existsSync()),
    'the camera files to be deleted',
  );
  await tester.pumpAndSettle();
}

/// An encoder that answers "no WebP" when the test says so.
class _SlowEncoder extends PhotoEncoder {
  final gate = Completer<void>();

  @override
  Future<Uint8List?> encodeWebp(Uint8List png) async {
    await gate.future;
    return null;
  }
}

/// A segmenter whose cutout waits for the test to end it.
class _StuckSegmenter extends FakeSegmenter {
  final Completer<Cutout> answer = Completer<Cutout>();

  @override
  Future<Cutout> cut(File photo) {
    cuts++;
    return answer.future;
  }
}

/// Fails the first save with [error]; later saves keep the PNG.
class _FailsOnce extends PhotoEncoder {
  _FailsOnce(this.error);

  final Object error;
  bool failed = false;

  @override
  Future<Uint8List?> encodeWebp(Uint8List png) async {
    if (failed) return null;
    failed = true;
    throw error;
  }
}

class _Unreadable extends FakePipeline {
  _Unreadable() : super(result: const PhotoTimedOut());

  @override
  Future<Uint8List> useAsItIs(File photo) async =>
      throw const FileSystemException('cannot read');
}

/// A store that can say another collection took its place.
class _SwapStore extends CollectionStore {
  _SwapStore({required super.file, super.saveDelay});

  int swaps = 0;

  @override
  int get swapCount => swaps;
}

class _LockedStore extends CollectionStore {
  _LockedStore()
    : super(
        file: CollectionFile(() async => Directory.systemTemp),
        saveDelay: const Duration(days: 1),
      );

  @override
  bool get readOnly => true;
}

void main() {
  testWidgets('Back while the photo is saved closes only the photo page', (
    tester,
  ) async {
    final encoder = _SlowEncoder();
    final world = World(encoder: encoder);
    await pumpDetail(tester, 'alpha', world: world);
    await takePhoto(tester);
    await tester.tap(keep);
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    // The page still slides away when the save ends.
    encoder.gate.complete();
    await realUntil(
      tester,
      () => world.shots.every((f) => !f.existsSync()),
      'the save to end',
    );
    await tester.pumpAndSettle();

    expect(find.byType(MugDetailScreen), findsOneWidget);
    expect(world.savedFiles(), contains('photos/alpha.png'));
  });

  group('a session that saves nothing', () {
    for (final (name, button) in [
      ('add', add),
      ('replace', add),
      ('remove', remove),
    ]) {
      testWidgets('$name my photo says why and does nothing', (tester) async {
        final entry = name == 'add'
            ? owned()
            : CollectionEntry(
                mark: Mark.owned,
                added: DateTime(2026, 12, 1),
                photo: 'photos/alpha.png',
              );
        final store = _LockedStore()
          ..value = CollectionState(loaded: true, entries: {'alpha': entry});
        final world = await pumpDetail(
          tester,
          'alpha',
          world: World(store: store),
        );
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text(Strings.collectionReadOnly), findsOneWidget);
        expect(find.text(Strings.photoRemoveTitle), findsNothing);
        expect(world.cameras, isEmpty);
        expect(shutter, findsNothing);
        expect(store.value.entryOf('alpha')!.photo, entry.photo);
        await tester.pumpAndSettle(const Duration(seconds: 6));
      });
    }
  });

  group('a cutout that takes too long', () {
    testWidgets('says so, frees the segmenter, and ignores a late answer', (
      tester,
    ) async {
      final segmenter = _StuckSegmenter();
      final world = await pumpDetail(
        tester,
        'alpha',
        world: World(
          pipeline: PhotoPipeline(
            segmenter,
            cutTimeout: const Duration(seconds: 5),
          ),
        ),
      );

      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.tap(shutter);
      await tester.pump();
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();

      expect(find.text(Strings.photoCutoutSlow), findsOneWidget);
      expect(find.text(Strings.photoNoCutout), findsNothing);
      expect(retake, findsOneWidget);
      expect(asIs, findsOneWidget);
      expect(segmenter.releases, 1);

      // The stuck call ends at last: nothing changes and nothing throws.
      segmenter.answer.completeError(const CutoutFailed('late'));
      await tester.pumpAndSettle();

      expect(find.text(Strings.photoCutoutSlow), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(world.savedFiles(), isEmpty);
    });

    testWidgets('the slow message is a "choice" screen like the others', (
      tester,
    ) async {
      await pumpDetail(
        tester,
        'alpha',
        world: World(pipeline: FakePipeline(result: const PhotoTimedOut())),
      );

      await takePhoto(tester);

      expect(find.text(Strings.photoCutoutSlow), findsOneWidget);
      expect(retake, findsOneWidget);
      expect(asIs, findsOneWidget);
    });
  });

  group('a save that fails', () {
    const full = FileSystemException(
      'write failed',
      '',
      OSError('No space left on device', 28),
    );

    for (final (name, error, message) in [
      ('once', const FileSystemException('no'), () => Strings.photoFailed),
      ('on a full phone', full, () => Strings.phoneFull),
      (
        'with a wrapped full phone',
        AsyncError(full, StackTrace.empty),
        () => Strings.phoneFull,
      ),
    ]) {
      testWidgets('$name keeps the picture for another Keep', (tester) async {
        final world = await pumpDetail(
          tester,
          'alpha',
          world: World(
            encoder: _FailsOnce(error),
            entries: {
              'alpha': CollectionEntry(
                mark: Mark.owned,
                added: DateTime(2026, 12, 1),
                photo: 'photos/alpha.png',
              ),
            },
          ),
        );
        final old = File('${world.docs.path}/photos/alpha.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync([1, 2, 3]);
        await takePhoto(tester);
        Uint8List shown() =>
            (tester
                        .widget<MugImage>(
                          find.byKey(const ValueKey('photo-preview')),
                        )
                        .image
                    as MemoryImage)
                .bytes;
        final picture = shown();

        await tester.tap(keep);
        await settleReal(tester, find.text(message()));

        expect(find.text(message()), findsOneWidget);
        expect(
          tester.getSemantics(find.text(message())),
          isSemantics(isLiveRegion: true),
        );
        expect(shown(), same(picture));
        expect(keep, findsOneWidget);
        expect(retake, findsOneWidget);
        expect(old.readAsBytesSync(), [1, 2, 3]);

        await tester.ensureVisible(keep);
        await tester.pumpAndSettle();
        await keepIt(tester, world);

        expect(old.readAsBytesSync(), picture);
      });
    }

    testWidgets('is not what an unreadable photo says', (tester) async {
      await pumpDetail(tester, 'alpha', world: World(pipeline: _Unreadable()));
      await takePhoto(tester);

      await tester.tap(asIs);
      await tester.pumpAndSettle();

      expect(find.text(Strings.photoUnreadable), findsOneWidget);
      expect(find.text(Strings.photoFailed), findsNothing);
      expect(retake, findsOneWidget);
      expect(keep, findsNothing);
    });
  });

  group('back on the finished picture', () {
    Future<void> systemBack(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    Future<void> arrowBack(WidgetTester tester) async {
      await tester.tap(find.byType(DogEarBack));
      await tester.pumpAndSettle();
    }

    Finder answer(String label) => find.descendant(
      of: find.byType(PencilNoteDialog),
      matching: find.text(label),
    );

    for (final (name, back) in [
      ('system Back', systemBack),
      ('the arrow', arrowBack),
    ]) {
      testWidgets('$name asks, and Keep saves and leaves', (tester) async {
        final world = await pumpDetail(tester, 'alpha');
        await takePhoto(tester);

        await back(tester);
        expect(find.text(Strings.photoLeaveTitle), findsOneWidget);
        expectAnswers(
          tester,
          red: Strings.photoKeep,
          white: Strings.photoLeave,
          no: Strings.photoKeep,
        );

        await tester.tap(answer(Strings.photoKeep));
        await settleReal(tester, add);
        await realUntil(
          tester,
          () => world.shots.every((f) => !f.existsSync()),
          'the camera files to be deleted',
        );
        await tester.pumpAndSettle();

        expect(world.store.value.entryOf('alpha')!.photo, isNotNull);
        expect(world.savedFiles(), isNotEmpty);
        expect(keep, findsNothing);
        expect(find.byType(PencilNoteDialog), findsNothing);
      });

      testWidgets('$name asks, and leaving saves nothing', (tester) async {
        final world = await pumpDetail(tester, 'alpha');
        await takePhoto(tester);

        await back(tester);
        await tester.tap(answer(Strings.photoLeave));
        await tester.pumpAndSettle();
        await realUntil(
          tester,
          () => world.shots.every((f) => !f.existsSync()),
          'the camera files to be deleted',
        );

        expect(world.store.value.entryOf('alpha')!.photo, isNull);
        expect(world.savedFiles(), isEmpty);
        expect(keep, findsNothing);
        expect(add, findsOneWidget);
      });

      testWidgets('$name asks, and closing the question stays', (tester) async {
        final world = await pumpDetail(tester, 'alpha');
        await takePhoto(tester);

        await back(tester);
        await systemBack(tester);
        expect(find.byType(PencilNoteDialog), findsNothing);
        expect(keep, findsOneWidget);

        await back(tester);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(find.byType(PencilNoteDialog), findsNothing);
        expect(keep, findsOneWidget);
        expect(world.savedFiles(), isEmpty);
        expect(world.shots.single.existsSync(), isTrue);
      });
    }

    testWidgets('the message with Retake is left without a question', (
      tester,
    ) async {
      await pumpDetail(
        tester,
        'alpha',
        world: World(pipeline: FakePipeline(result: const PhotoTimedOut())),
      );
      await takePhoto(tester);

      await systemBack(tester);

      expect(find.byType(PencilNoteDialog), findsNothing);
      expect(retake, findsNothing);
      expect(add, findsOneWidget);
    });
  });

  group('leaving the photo flow', () {
    test('a screen that closes after the next one opened does not stop its '
        'cut (review L5)', () {
      final segmenter = FakeSegmenter.unavailable();
      final pipeline = FakePipeline(segmenter: segmenter);
      final scan = pipeline.enter();
      final photo = pipeline.enter();
      pipeline.leave(scan);
      expect(segmenter.releases, 0);
      expect(pipeline.bakeCancels, 0);
      pipeline.leave(photo);
      expect(segmenter.releases, 1);
      expect(pipeline.bakeCancels, 1);
    });

    testWidgets('stops a running bake', (tester) async {
      final pipeline = FakePipeline();
      await pumpDetail(tester, 'alpha', world: World(pipeline: pipeline));
      expect(pipeline.bakeCancels, 0);

      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(Strings.captureClose));
      await tester.pumpAndSettle();

      expect(pipeline.bakeCancels, 1);
    });

    testWidgets('frees the native segmenter', (tester) async {
      final segmenter = FakeSegmenter.unavailable();
      await pumpDetail(
        tester,
        'alpha',
        world: World(pipeline: FakePipeline(segmenter: segmenter)),
      );
      expect(segmenter.releases, 0);

      // Open the flow and close the camera at once: the flow ends.
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(Strings.captureClose));
      await tester.pumpAndSettle();

      expect(segmenter.warmUps, 1);
      expect(segmenter.releases, 1);
    });
  });

  group('diagnostics', () {
    testWidgets('the readout follows the flow and is gone without them', (
      tester,
    ) async {
      final d = CaptureDiagnostics();
      final world = World(diagnostics: d);
      await pumpDetail(tester, 'alpha', world: world);
      final panel = find.byKey(const ValueKey('diagnostics-panel'));

      await takePhoto(tester);

      expect(panel, findsOneWidget);
      expect(find.textContaining('photo taken'), findsOneWidget);

      await keepIt(tester, world);

      expect(d.events.last, endsWith('saved alpha'));
      expect(panel, findsNothing);
    });

    testWidgets('there is no readout in a normal build', (tester) async {
      await pumpDetail(tester, 'alpha');

      await takePhoto(tester);

      expect(find.byKey(const ValueKey('diagnostics-panel')), findsNothing);
    });
  });

  group('the button', () {
    testWidgets('shows on an owned mug only', (tester) async {
      await pumpDetail(tester, 'alpha');
      expect(add, findsOneWidget);
      expect(find.text(Strings.photoAdd), findsOneWidget);
    });

    testWidgets('is not on a mug with no mark', (tester) async {
      await pumpDetail(tester, 'alpha', world: World(entries: {}));
      expect(add, findsNothing);
    });

    testWidgets('is not on a wishlist mug', (tester) async {
      final world = World(
        entries: {
          'alpha': CollectionEntry(
            mark: Mark.wishlist,
            added: DateTime(2026, 12, 1),
          ),
        },
      );
      await pumpDetail(tester, 'alpha', world: world);
      expect(add, findsNothing);
    });

    testWidgets('is not there without the capture services', (tester) async {
      await pumpDetail(tester, 'alpha', withServices: false);
      expect(add, findsNothing);
    });

    testWidgets('appears and disappears with the owned mark', (tester) async {
      final world = await pumpDetail(tester, 'alpha');
      expect(add, findsOneWidget);

      world.store.toggle('alpha', Mark.owned);
      await tester.pumpAndSettle();

      expect(add, findsNothing);
    });
  });

  group('keep', () {
    testWidgets('writes photos/<id>.png and deletes the camera file', (
      tester,
    ) async {
      final world = await pumpDetail(tester, 'alpha');
      final pipeline = world.pipeline as FakePipeline;
      pipeline.result = PhotoReady(tinyPng(width: 12, height: 12));

      await takePhoto(tester);
      expect(keep, findsOneWidget);
      expect(retake, findsOneWidget);
      // Nothing is saved before Keep.
      expect(world.savedFiles(), isEmpty);

      await keepIt(tester, world);

      expect(world.savedFiles(), ['photos/alpha.png']);
      expect(
        File('${world.docs.path}/photos/alpha.png').readAsBytesSync(),
        (pipeline.result as PhotoReady).png,
      );
      expect(world.shots.single.existsSync(), isFalse);
      expect(world.cameraDir.listSync(), isEmpty);
      final entry = world.store.value.entryOf('alpha')!;
      expect(entry.photo, 'photos/alpha.png');
      expect(entry.toJson()['photo'], 'photos/alpha.png');
      // Back on the detail screen, which now offers a retake and a removal.
      expect(find.text(Strings.photoReplace), findsOneWidget);
      expect(remove, findsOneWidget);
    });

    testWidgets('the detail picture is the photo, at the size it is drawn', (
      tester,
    ) async {
      final world = await pumpDetail(tester, 'alpha');
      expect(find.byType(MugImage), findsNothing, reason: 'no photo yet');
      expect(find.byType(PencilMug), findsOneWidget, reason: 'the placeholder');

      await takePhoto(tester);
      await keepIt(tester, world);

      final image = tester.widget<MugImage>(find.byType(MugImage)).image;
      expect(image, isA<PhotoFileImage>());
      final inner = tester.widget<Image>(
        find.descendant(
          of: find.byType(MugImage),
          matching: find.byType(Image),
        ),
      );
      // Decoded at the frame size, not at full size.
      expect(inner.image, isA<ResizeImage>());
      expect(world.store.value.entryOf('alpha')!.photo, isNotNull);
    });
  });

  group('a photo from the gallery', () {
    final gallery = find.byKey(const ValueKey('capture-gallery'));

    File ownPicture() {
      final dir = Directory.systemTemp.createTempSync('gallery');
      addTearDown(() => dir.deleteSync(recursive: true));
      return File('${dir.path}/mine.jpg')..writeAsBytesSync(tinyPng());
    }

    Future<void> choose(WidgetTester tester) async {
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.text(Strings.scanChoosePhoto), findsOneWidget);
      await tester.tap(gallery);
      await tester.pumpAndSettle();
    }

    /// Lets a delete that should not happen have its time.
    Future<void> wait(WidgetTester tester) => tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );

    testWidgets('is previewed and kept, and only let go', (tester) async {
      final file = ownPicture();
      final world = World(pickPhoto: () async => file);
      await pumpDetail(tester, 'alpha', world: world);

      await choose(tester);
      expect(find.byKey(const ValueKey('photo-preview')), findsOneWidget);
      expect(world.shots, isEmpty);
      expect(world.discarded, isEmpty);

      await tester.tap(keep);
      await settleReal(tester, add);
      await wait(tester);

      expect(world.savedFiles(), contains('photos/alpha.png'));
      expect(world.discarded, [file.path]);
      expect(file.existsSync(), isTrue);
    });

    testWidgets('Retake opens the camera page again and lets the file go', (
      tester,
    ) async {
      final file = ownPicture();
      final world = World(pickPhoto: () async => file);
      await pumpDetail(tester, 'alpha', world: world);
      await choose(tester);

      await tester.tap(retake);
      await tester.pumpAndSettle();
      await wait(tester);

      expect(gallery, findsOneWidget);
      expect(shutter, findsOneWidget);
      expect(world.discarded, [file.path]);
      expect(file.existsSync(), isTrue);
    });

    testWidgets('leaving without keeping lets the file go', (tester) async {
      final file = ownPicture();
      final world = World(pickPhoto: () async => file);
      await pumpDetail(tester, 'alpha', world: world);
      await choose(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.photoLeave));
      await tester.pumpAndSettle();
      await wait(tester);

      expect(world.savedFiles(), isEmpty);
      expect(world.discarded, [file.path]);
      expect(file.existsSync(), isTrue);
    });

    testWidgets('cancelling stays on the camera page', (tester) async {
      final world = World();
      await pumpDetail(tester, 'alpha', world: world);

      await choose(tester);

      expect(gallery, findsOneWidget);
      expect(shutter, findsOneWidget);
      expect(world.discarded, isEmpty);
    });

    testWidgets('a gallery that cannot be opened says so', (tester) async {
      final world = World(pickPhoto: () async => throw Exception('none'));
      await pumpDetail(tester, 'alpha', world: world);

      await choose(tester);

      expect(find.text(Strings.scanGalleryFailed), findsOneWidget);
      expect(shutter, findsOneWidget);
    });

    testWidgets('works without the camera permission', (tester) async {
      final file = ownPicture();
      final world = World(
        pickPhoto: () async => file,
        openFailure: CameraFailure.permissionDenied,
      );
      await pumpDetail(tester, 'alpha', world: world);

      await choose(tester);

      expect(find.byKey(const ValueKey('photo-preview')), findsOneWidget);
    });

    testWidgets('a pick that ends after Close is let go', (tester) async {
      final file = ownPicture();
      final picked = Completer<File?>();
      final world = World(pickPhoto: () => picked.future);
      await pumpDetail(tester, 'alpha', world: world);
      await choose(tester);

      await tester.tap(find.byTooltip(Strings.captureClose));
      await tester.pumpAndSettle();
      picked.complete(file);
      await tester.pumpAndSettle();
      await wait(tester);

      expect(world.discarded, [file.path]);
      expect(file.existsSync(), isTrue);
    });

    for (final failure in [null, CameraFailure.permissionDenied]) {
      testWidgets('at 320 wide with the largest text the button is in reach, '
          'camera ${failure?.name ?? 'on'}', (tester) async {
        tester.view
          ..physicalSize = const Size(320, 640)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final world = World(openFailure: failure);
        await pumpDetail(tester, 'alpha', world: world);

        await choose(tester);

        final box = tester.getRect(gallery);
        expect(box.height, greaterThanOrEqualTo(48));
        expect(box.left, greaterThanOrEqualTo(0));
        expect(box.right, lessThanOrEqualTo(320));
        expect(box.bottom, lessThanOrEqualTo(640));
        final close = failure == null
            ? find.byTooltip(Strings.captureClose)
            : find.byKey(const ValueKey('capture-close'));
        expect(tester.getRect(close).bottom, lessThanOrEqualTo(640));
        expect(close.hitTestable(), findsOneWidget);
        expect(gallery.hitTestable(), findsOneWidget);
        if (failure == null) {
          expect(shutter.hitTestable(), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('retake', () {
    testWidgets('on the preview deletes the shot and writes nothing', (
      tester,
    ) async {
      final world = await pumpDetail(tester, 'alpha');
      await takePhoto(tester);

      await tester.tap(retake);
      await tester.pumpAndSettle();
      await realUntil(
        tester,
        () => !world.shots.first.existsSync(),
        'the shot to be deleted',
      );

      // The camera is open again with a second session; the first file is gone.
      expect(world.cameras, hasLength(2));
      expect(world.shots.first.existsSync(), isFalse);
      expect(world.savedFiles(), isEmpty);

      // Close the camera: the first picture is still there to keep (review
      // L6). Back ends the flow, nothing saved, nothing left over.
      await tester.tap(find.byTooltip(Strings.captureClose));
      await tester.pumpAndSettle();
      expect(keep, findsOneWidget);
      expect(find.byKey(const ValueKey('photo-preview')), findsOneWidget);
      await tester.tap(find.byTooltip(Strings.back));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.photoLeave));
      await tester.pumpAndSettle();
      await realUntil(
        tester,
        () => world.cameraDir.listSync().isEmpty,
        'the camera files to be deleted',
      );

      expect(find.text(Strings.photoAdd), findsOneWidget);
      expect(world.savedFiles(), isEmpty);
      expect(world.cameraDir.listSync(), isEmpty);
      expect(world.store.value.entryOf('alpha')!.photo, isNull);
    });

    testWidgets('leaving the preview with back deletes the camera file', (
      tester,
    ) async {
      final world = await pumpDetail(tester, 'alpha');
      await takePhoto(tester);

      await tester.tap(find.byTooltip(Strings.back));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.photoLeave));
      await tester.pumpAndSettle();
      await realUntil(
        tester,
        () => world.cameraDir.listSync().isEmpty,
        'the camera file to be deleted',
      );

      expect(world.savedFiles(), isEmpty);
      expect(world.cameraDir.listSync(), isEmpty);
      expect(find.text(Strings.photoAdd), findsOneWidget);
    });

    testWidgets('closing the camera at once ends the flow', (tester) async {
      final world = await pumpDetail(tester, 'alpha');

      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(Strings.captureClose));
      await tester.pumpAndSettle();

      expect(find.text(Strings.photoAdd), findsOneWidget);
      expect(world.pipeline, isA<FakePipeline>());
      expect((world.pipeline as FakePipeline).made, 0);
      expect(world.savedFiles(), isEmpty);
    });

    testWidgets('a second photo replaces the first', (tester) async {
      final world = await pumpDetail(tester, 'alpha');
      final pipeline = world.pipeline as FakePipeline;
      pipeline.result = PhotoReady(tinyPng(width: 8, height: 8));
      await takePhoto(tester);
      await keepIt(tester, world);
      final firstAt = world.store.value.entryOf('alpha')!.photoAt!;

      pipeline.result = PhotoReady(tinyPng(width: 20, height: 20));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await takePhoto(tester);
      await keepIt(tester, world);

      expect(world.savedFiles(), ['photos/alpha.png']);
      expect(
        File('${world.docs.path}/photos/alpha.png').readAsBytesSync(),
        (pipeline.result as PhotoReady).png,
      );
      expect(world.store.value.entryOf('alpha')!.photoAt, greaterThan(firstAt));
      expect(world.cameraDir.listSync(), isEmpty);
    });
  });

  group('no cutout', () {
    for (final (name, result, message) in [
      ('unavailable', const PhotoUnavailable(), Strings.photoNoCutout),
      ('failed', const PhotoFailed(), Strings.photoCutoutFailed),
      ('refused', FakePipeline.refused(), Strings.photoRefused),
    ]) {
      testWidgets('$name leads to Retake or Use the photo as it is', (
        tester,
      ) async {
        final world = await pumpDetail(
          tester,
          'alpha',
          world: World(pipeline: FakePipeline(result: result)),
        );

        await takePhoto(tester);

        expect(find.text(message), findsOneWidget);
        expect(retake, findsOneWidget);
        expect(asIs, findsOneWidget);
        expect(keep, findsNothing);
        expect(world.savedFiles(), isEmpty);
        // A phone that never cuts out gains nothing from another photo.
        final never = result is PhotoUnavailable;
        expect(tester.widget<PencilButton>(asIs).primary, never);
        expect(tester.widget<PencilButton>(retake).primary, !never);
        expect(
          tester.getTopLeft(asIs).dy < tester.getTopLeft(retake).dy,
          never,
        );
      });
    }

    testWidgets('Use the photo as it is previews, then Keep saves it', (
      tester,
    ) async {
      final pipeline = FakePipeline(
        result: const PhotoUnavailable(),
        asItIs: tinyPng(width: 24, height: 24),
      );
      final world = await pumpDetail(
        tester,
        'alpha',
        world: World(pipeline: pipeline),
      );
      await takePhoto(tester);

      await tester.tap(asIs);
      await tester.pumpAndSettle();
      expect(pipeline.asIsCalls, 1);
      expect(keep, findsOneWidget);
      await keepIt(tester, world);

      expect(
        File('${world.docs.path}/photos/alpha.png').readAsBytesSync(),
        pipeline.asItIs,
      );
      expect(world.cameraDir.listSync(), isEmpty);
    });

    testWidgets('Retake from the choice opens the camera again', (
      tester,
    ) async {
      final world = await pumpDetail(
        tester,
        'alpha',
        world: World(pipeline: FakePipeline(result: const PhotoUnavailable())),
      );
      await takePhoto(tester);

      await tester.tap(retake);
      await tester.pumpAndSettle();
      await realUntil(
        tester,
        () => !world.shots.first.existsSync(),
        'the shot to be deleted',
      );

      expect(world.cameras, hasLength(2));
      expect(shutter, findsOneWidget);
      expect(world.shots.first.existsSync(), isFalse);
    });

    testWidgets('the as-it-is path with the real pipeline saves a square', (
      tester,
    ) async {
      // A real 300 by 200 photo on disk, a segmenter that is unavailable, and
      // the real pipeline: the saved picture is canvas-sized.
      final world = World(pipeline: PhotoPipeline(FakeSegmenter.unavailable()));
      final photo = RgbaImage.blank(300, 200);
      for (var i = 0; i < photo.pixels.length; i += 4) {
        photo.pixels.setRange(i, i + 4, const [30, 120, 200, 255]);
      }
      final real = encodePng(photo);
      final services = CaptureServices(
        photos: world.photos,
        pipeline: world.pipeline,
        camera: () {
          final shot = File('${world.cameraDir.path}/real.jpg')
            ..writeAsBytesSync(real);
          world.shots.add(shot);
          return FakeCameraGateway(photoPath: shot.path);
        },
      );
      addTearDown(world.dispose);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: fixtureCatalog()),
          collection: world.store,
          capture: services,
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushReplacementNamed(AppRoutes.mug('alpha'));
      await tester.pumpAndSettle();

      await takePhoto(tester);
      await settleReal(tester, asIs);
      await tester.tap(asIs);
      await tester.pump();
      await settleReal(tester, keep);
      await keepIt(tester, world);

      final saved = File('${world.docs.path}/photos/alpha.png');
      expect(saved.existsSync(), isTrue);
      final size = await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(saved.readAsBytesSync());
        final image = (await codec.getNextFrame()).image;
        return (image.width, image.height);
      });
      expect(size, (PhotoCanvas.size, PhotoCanvas.size));
      expect(world.shots.single.existsSync(), isFalse);
    });
  });

  group('style C cut-out', () {
    testWidgets('a baked cut-out previews bare and Keep saves its flag', (
      tester,
    ) async {
      final pipeline = FakePipeline(
        result: PhotoReady(tinyPng(width: 12, height: 12), cutout: true),
      );
      final world = await pumpDetail(
        tester,
        'alpha',
        world: World(pipeline: pipeline),
      );

      await takePhoto(tester);

      expect(
        tester
            .widget<MugImage>(find.byKey(const ValueKey('photo-preview')))
            .cutout,
        isTrue,
      );
      // The seed of the cut is the mug id.
      expect(pipeline.lastSeed, 'alpha');
      await keepIt(tester, world);

      final entry = world.store.value.entryOf('alpha')!;
      expect(entry.photo, 'photos/alpha.png');
      expect(entry.photoCutout, isTrue);
      expect(entry.toJson()['photoCutout'], isTrue);
    });

    testWidgets('the print-card fallback has no flag', (tester) async {
      final world = await pumpDetail(
        tester,
        'alpha',
        world: World(
          pipeline: FakePipeline(
            result: PhotoReady(tinyPng(width: 12, height: 12)),
          ),
        ),
      );

      await takePhoto(tester);
      expect(
        tester
            .widget<MugImage>(find.byKey(const ValueKey('photo-preview')))
            .cutout,
        isFalse,
      );
      await keepIt(tester, world);

      final entry = world.store.value.entryOf('alpha')!;
      expect(entry.photo, 'photos/alpha.png');
      expect(entry.photoCutout, isFalse);
      expect(entry.toJson().containsKey('photoCutout'), isFalse);
    });

    testWidgets('a photo as it is has no flag, after a cut-out was retaken', (
      tester,
    ) async {
      final pipeline = FakePipeline(
        result: PhotoReady(tinyPng(width: 12, height: 12), cutout: true),
        asItIs: tinyPng(width: 24, height: 24),
      );
      final world = await pumpDetail(
        tester,
        'alpha',
        world: World(pipeline: pipeline),
      );
      await takePhoto(tester);
      expect(keep, findsOneWidget);

      // Retake, the next one is refused: use it as it is.
      pipeline.result = FakePipeline.refused();
      await tester.tap(retake);
      await tester.pumpAndSettle();
      await tester.tap(shutter);
      await tester.pumpAndSettle();
      await tester.tap(asIs);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<MugImage>(find.byKey(const ValueKey('photo-preview')))
            .cutout,
        isFalse,
      );
      await keepIt(tester, world);

      expect(world.store.value.entryOf('alpha')!.photoCutout, isFalse);
    });

    testWidgets('a new photo without the flag replaces a cut-out photo', (
      tester,
    ) async {
      final pipeline = FakePipeline(
        result: PhotoReady(tinyPng(width: 8, height: 8), cutout: true),
      );
      final world = await pumpDetail(
        tester,
        'alpha',
        world: World(pipeline: pipeline),
      );
      await takePhoto(tester);
      await keepIt(tester, world);
      expect(world.store.value.entryOf('alpha')!.photoCutout, isTrue);

      pipeline.result = PhotoReady(tinyPng(width: 9, height: 9));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await takePhoto(tester);
      await keepIt(tester, world);

      expect(world.store.value.entryOf('alpha')!.photoCutout, isFalse);
    });

    for (final (name, segmenter) in [
      ('a failing segmenter', FakeSegmenter.failing()),
      ('an unavailable segmenter', FakeSegmenter.unavailable()),
      (
        'a mask the cut-out refuses (it touches the frame)',
        FakeSegmenter(cutout: _touchingFrame()),
      ),
    ]) {
      testWidgets('with $name nothing is baked and the old look stays', (
        tester,
      ) async {
        // The real pipeline, a real shot on disk.
        final world = World(pipeline: PhotoPipeline(segmenter));
        final services = CaptureServices(
          photos: world.photos,
          pipeline: world.pipeline,
          camera: () {
            final shot = File('${world.cameraDir.path}/real.jpg')
              ..writeAsBytesSync(tinyPng(width: 30, height: 20));
            world.shots.add(shot);
            return FakeCameraGateway(photoPath: shot.path);
          },
        );
        addTearDown(world.dispose);
        await tester.pumpWidget(
          MukihyllyApp(
            repository: fakeRepository(catalog: fixtureCatalog()),
            collection: world.store,
            capture: services,
          ),
        );
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .pushReplacementNamed(AppRoutes.mug('alpha'));
        await tester.pumpAndSettle();

        await takePhoto(tester);
        // The preview (Keep) or the choice (as it is): the bake is over.
        await settleReal(
          tester,
          find.byWidgetPredicate(
            (w) =>
                w.key == const ValueKey('photo-keep') ||
                w.key == const ValueKey('photo-as-is'),
          ),
        );

        if (keep.evaluate().isEmpty) {
          // Failed or unavailable: the choice. Use the photo as it is.
          await settleReal(tester, asIs);
          await tester.tap(asIs);
          await tester.pump();
          await settleReal(tester, keep);
        }
        expect(
          tester
              .widget<MugImage>(find.byKey(const ValueKey('photo-preview')))
              .cutout,
          isFalse,
        );
        await keepIt(tester, world);

        final entry = world.store.value.entryOf('alpha')!;
        expect(entry.photo, 'photos/alpha.png');
        expect(entry.photoCutout, isFalse);
      });
    }

    testWidgets(
      'the real pipeline bakes the style C cut-out and Keep saves it',
      (tester) async {
        final world = World(
          pipeline: PhotoPipeline(FakeSegmenter(cutout: _goodMug())),
        );
        final services = CaptureServices(
          photos: world.photos,
          pipeline: world.pipeline,
          camera: () {
            final shot = File('${world.cameraDir.path}/real.jpg')
              ..writeAsBytesSync(tinyPng(width: 30, height: 20));
            world.shots.add(shot);
            return FakeCameraGateway(photoPath: shot.path);
          },
        );
        addTearDown(world.dispose);
        await tester.pumpWidget(
          MukihyllyApp(
            repository: fakeRepository(catalog: fixtureCatalog()),
            collection: world.store,
            capture: services,
          ),
        );
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .pushReplacementNamed(AppRoutes.mug('alpha'));
        await tester.pumpAndSettle();

        await takePhoto(tester);
        await settleReal(tester, keep);
        expect(
          tester
              .widget<MugImage>(find.byKey(const ValueKey('photo-preview')))
              .cutout,
          isTrue,
        );
        await keepIt(tester, world);

        final saved = File('${world.docs.path}/photos/alpha.png');
        final size = await tester.runAsync(() async {
          final codec = await ui.instantiateImageCodec(saved.readAsBytesSync());
          final image = (await codec.getNextFrame()).image;
          return (image.width, image.height);
        });
        expect(size, (512, 512));
        expect(world.store.value.entryOf('alpha')!.photoCutout, isTrue);
      },
    );
  });

  testWidgets('taking the photo is near the top, removing it stays low', (
    tester,
  ) async {
    final world = World(
      entries: {
        'alpha': CollectionEntry(
          mark: Mark.owned,
          added: DateTime(2026, 12, 1),
          photo: 'photos/alpha.png',
          photoAt: 1,
        ),
      },
    );
    await pumpDetail(tester, 'alpha', world: world);
    double top(String key) => tester.getTopLeft(find.byKey(ValueKey(key))).dy;
    expect(top('photo-add'), greaterThan(top('mug-state')));
    expect(top('photo-add'), lessThan(top('copies-fewer')));
    expect(top('photo-remove'), greaterThan(top('copies-fewer')));
  });

  group('remove from the shelf, with the real janitor', () {
    for (final undo in [true, false]) {
      testWidgets(
        undo
            ? 'the file stays past the grace and Undo brings it back'
            : 'the file goes once the page is left',
        (tester) async {
          final world = World(
            entries: {
              'alpha': CollectionEntry(
                mark: Mark.owned,
                added: DateTime(2026, 12, 1),
                photo: 'photos/alpha.png',
                photoAt: 1,
              ),
            },
          );
          final file = File('${world.docs.path}/photos/alpha.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(tinyPng(width: 4, height: 4));
          final janitor = PhotoJanitor(
            collection: world.store,
            photos: world.photos,
          )..start();
          addTearDown(janitor.dispose);
          await pumpDetail(tester, 'alpha', world: world);

          final line = find.byKey(const ValueKey('remove-from-shelf'));
          await tester.ensureVisible(line);
          await tester.pump();
          await tester.tap(line);
          await tester.pumpAndSettle();
          // It has a photo: asked first.
          await tester.tap(find.text(Strings.photoRemoveConfirm));
          await tester.pumpAndSettle();
          await tester.pump(PhotoJanitor.defaultGrace * 2);
          expect(file.existsSync(), isTrue);

          if (undo) {
            await tester.tap(find.byKey(const ValueKey('page-undo')));
            await tester.pumpAndSettle();
            await tester.pump(PhotoJanitor.defaultGrace * 2);
            expect(world.store.value.entryOf('alpha')!.photo, isNotNull);
            expect(file.existsSync(), isTrue);
          } else {
            tester
                .state<NavigatorState>(find.byType(Navigator))
                .pushReplacementNamed(AppRoutes.shelf);
            await tester.pumpAndSettle();
            await realUntil(
              tester,
              () => !file.existsSync(),
              'the photo to be deleted',
            );
            expect(file.existsSync(), isFalse);
          }
        },
      );
    }
  });

  group('remove', () {
    Future<World> withPhoto(WidgetTester tester) async {
      final world = await pumpDetail(tester, 'alpha');
      await takePhoto(tester);
      await keepIt(tester, world);
      return world;
    }

    testWidgets('asks first, and Cancel keeps the photo', (tester) async {
      final world = await withPhoto(tester);

      await tester.ensureVisible(remove);
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(find.text(Strings.photoRemoveTitle), findsOneWidget);
      await tester.tap(find.widgetWithText(PencilButton, Strings.photoCancel));
      await tester.pumpAndSettle();

      expect(world.store.value.entryOf('alpha')!.photo, isNotNull);
      expect(world.savedFiles(), ['photos/alpha.png']);
    });

    Future<(World, _SpyFile)> spyWorld(WidgetTester tester) async {
      final dir = Directory.systemTemp.createTempSync('spy-collection');
      addTearDown(() => dir.deleteSync(recursive: true));
      final spy = _SpyFile(() async => dir);
      final world = World(
        store: _SwapStore(file: spy, saveDelay: const Duration(days: 1))
          ..value = CollectionState(entries: {'alpha': owned()}, loaded: true),
      );
      addTearDown(world.store.dispose);
      spy.photosRoot = world.docs;
      await pumpDetail(tester, 'alpha', world: world);
      await takePhoto(tester);
      await keepIt(tester, world);
      return (world, spy);
    }

    Future<void> confirmRemove(WidgetTester tester) async {
      await tester.ensureVisible(remove);
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      await tester.tap(remove);
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(PencilButton, Strings.photoRemoveConfirm),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Remove saves the collection before the file is deleted', (
      tester,
    ) async {
      final (world, spy) = await spyWorld(tester);
      await confirmRemove(tester);
      await realUntil(
        tester,
        () =>
            world.savedFiles().every((f) => f == 'user_data.json') ||
            world.savedFiles().isEmpty,
        'the photo file to be deleted',
      );
      final last = spy.writes.last;
      expect(
        last.$1,
        isNot(contains('photos/alpha')),
        reason: 'entry saved without the photo',
      );
      expect(last.$2, isTrue, reason: 'the file was still there at that save');
      expect(world.savedFiles(), isEmpty);
    });

    testWidgets('Remove keeps the file when the collection cannot be saved', (
      tester,
    ) async {
      final (world, spy) = await spyWorld(tester);
      spy.failing = true;
      await confirmRemove(tester);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      expect(world.store.value.entryOf('alpha')!.photo, isNull);
      expect(world.savedFiles(), [
        'photos/alpha.png',
      ], reason: 'the saved collection still points at it');
    });

    testWidgets('Remove deletes the file once a save works again', (
      tester,
    ) async {
      final (world, spy) = await spyWorld(tester);
      spy.failing = true;
      await confirmRemove(tester);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      expect(world.savedFiles(), ['photos/alpha.png']);

      spy.failing = false;
      unawaited(world.store.flush());
      await realUntil(
        tester,
        () => !world.savedFiles().contains('photos/alpha.png'),
        'the photo file to be deleted',
      );
      await tester.pumpAndSettle(const Duration(seconds: 12));
    });

    testWidgets('Remove leaves the file while an Undo holds the mug', (
      tester,
    ) async {
      final (world, spy) = await spyWorld(tester);
      spy.failing = true;
      await confirmRemove(tester);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      final release = world.store.undoHolds.hold('alpha');
      spy.failing = false;
      unawaited(world.store.flush());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      expect(world.savedFiles(), contains('photos/alpha.png'));

      release();
      await realUntil(
        tester,
        () => !world.savedFiles().contains('photos/alpha.png'),
        'the photo file to be deleted',
      );
      await tester.pumpAndSettle(const Duration(seconds: 12));
    });

    testWidgets('a late delete leaves the photo of swapped-in mugs alone', (
      tester,
    ) async {
      final (world, spy) = await spyWorld(tester);
      spy.failing = true;
      await confirmRemove(tester);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      // Another collection takes the place, then a save works again.
      (world.store as _SwapStore).swaps++;
      spy.failing = false;
      unawaited(world.store.flush());
      // The delete goes on between the fake and the real clock.
      for (var i = 0; i < 100; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }

      expect(world.savedFiles(), contains('photos/alpha.png'));
      await tester.pumpAndSettle(const Duration(seconds: 12));
    });

    testWidgets('Remove deletes the file and brings the placeholder back', (
      tester,
    ) async {
      final world = await withPhoto(tester);
      expect(
        tester.widget<MugImage>(find.byType(MugImage)).image,
        isA<PhotoFileImage>(),
      );

      await tester.ensureVisible(remove);
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      await tester.tap(remove);
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(PencilButton, Strings.photoRemoveConfirm),
      );
      await tester.pumpAndSettle();
      await realUntil(
        tester,
        () => world.savedFiles().isEmpty,
        'the photo file to be deleted',
      );

      expect(world.store.value.entryOf('alpha')!.photo, isNull);
      expect(world.savedFiles(), isEmpty);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 1000));
      await tester.pumpAndSettle();
      expect(find.byType(MugImage), findsNothing);
      expect(find.byType(PencilMug), findsOneWidget);
      expect(find.text(Strings.photoAdd), findsOneWidget);
      expect(remove, findsNothing);
    });
  });

  group('where the photo shows', () {
    Map<String, CollectionEntry> withPhotoEntry(Mark mark) => {
      'alpha': CollectionEntry(
        mark: mark,
        added: DateTime(2026, 12, 1),
        photo: 'photos/alpha.png',
        photoAt: 3,
      ),
    };

    testWidgets('on the shelf, in place of the placeholder', (tester) async {
      final world = World(entries: withPhotoEntry(Mark.owned));
      addTearDown(world.dispose);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: fixtureCatalog()),
          collection: world.store,
          capture: world.services,
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushReplacementNamed(AppRoutes.shelf);
      await tester.pumpAndSettle();

      final pictures = tester
          .widgetList<MugImage>(find.byType(MugImage))
          .map((m) => m.image)
          .toList();
      expect(pictures.whereType<PhotoFileImage>(), hasLength(1));
    });

    testWidgets('a wishlist mug keeps its file but shows no photo', (
      tester,
    ) async {
      final world = World(entries: withPhotoEntry(Mark.wishlist));
      await pumpDetail(tester, 'alpha', world: world);

      expect(find.byType(MugImage), findsNothing);
      expect(find.byType(PencilMug), findsOneWidget);
      expect(world.store.value.entryOf('alpha')!.photo, 'photos/alpha.png');
    });

    testWidgets('only the tile of the changed mug rebuilds', (tester) async {
      final world = World(entries: {'alpha': owned(), 'beta': owned()});
      addTearDown(world.dispose);
      await tester.pumpWidget(
        CaptureScope(
          services: world.services,
          child: MaterialApp(
            theme: AppTheme.light,
            home: CollectionScope(
              store: world.store,
              child: Column(
                children: [
                  MugPicture(mug: fixtureCatalog().mugs[0], size: 48),
                  MugPicture(mug: fixtureCatalog().mugs[1], size: 48),
                ],
              ),
            ),
          ),
        ),
      );
      final before = tester
          .widgetList<MugImage>(find.byType(MugImage))
          .toList();

      world.store.setPhoto('alpha', 'photos/alpha.png', at: 1);
      await tester.pump();
      final after = tester.widgetList<MugImage>(find.byType(MugImage)).toList();

      expect(identical(before[0], after[0]), isFalse, reason: 'alpha rebuilt');
      expect(after[0].image, isA<PhotoFileImage>());
      expect(identical(before[1], after[1]), isTrue, reason: 'beta untouched');

      // An unrelated change (a note on beta's neighbour) does not rebuild alpha.
      final alphaNow = after[0];
      world.store.setNote('beta', 'hello');
      await tester.pump();
      expect(
        identical(
          tester.widgetList<MugImage>(find.byType(MugImage)).first,
          alphaNow,
        ),
        isTrue,
      );
    });
  });

  group('pencil kit', () {
    void bigText(WidgetTester tester) {
      tester.view.physicalSize = const Size(411 * 2, 700 * 2);
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }

    testWidgets('the preview is a picture on a card, Keep is the main tap', (
      tester,
    ) async {
      bigText(tester);
      final world = await pumpDetail(tester, 'alpha');
      (world.pipeline as FakePipeline).result = PhotoReady(
        tinyPng(width: 12, height: 12),
      );
      await tester.scrollUntilVisible(
        add,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await takePhoto(tester);

      expect(
        find.ancestor(
          of: find.byType(MugImage),
          matching: find.byType(PencilCard),
        ),
        findsOneWidget,
      );
      expect(tester.widget<PencilButton>(keep).primary, isTrue);
      expect(tester.widget<PencilButton>(retake).primary, isFalse);
      expect(tester.takeException(), isNull);
    });

    for (final result in [const PhotoFailed(), const PhotoUnavailable()]) {
      testWidgets('the choice is words on flat paper and two kit buttons '
          '(${result.runtimeType})', (tester) async {
        bigText(tester);
        await pumpDetail(
          tester,
          'alpha',
          world: World(pipeline: FakePipeline(result: result)),
        );
        await tester.scrollUntilVisible(
          add,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(add);
        await tester.pumpAndSettle();
        await takePhoto(tester);

        expect(
          find.ancestor(
            of: find.byKey(const ValueKey('photo-message')),
            matching: find.byType(PrintedPanel),
          ),
          findsOneWidget,
        );
        // A phone that never cuts out: the photo as it is leads.
        final never = result is PhotoUnavailable;
        expect(tester.widget<PencilButton>(retake).primary, !never);
        expect(tester.widget<PencilButton>(asIs).primary, never);
        expect(tester.takeException(), isNull);
      });
    }

    for (final pictures in [true, false]) {
      testWidgets(
        'the remove confirm is a kit note with two kit buttons (catalog pictures: $pictures)',
        (tester) async {
          AppConfig.debugCatalogPictures = pictures;
          addTearDown(() => AppConfig.debugCatalogPictures = null);
          bigText(tester);
          final world = World(
            entries: {
              'alpha': CollectionEntry(
                mark: Mark.owned,
                added: DateTime(2026, 12, 1),
                photo: 'photos/alpha.png',
                photoAt: 1,
              ),
            },
          );
          await pumpDetail(
            tester,
            'alpha',
            world: world,
            images: pictures ? picturesOf({'alpha'}) : null,
          );
          await tester.scrollUntilVisible(
            remove,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.ensureVisible(remove);
          await tester.pumpAndSettle();
          await tester.tap(remove);
          await tester.pumpAndSettle();

          expect(find.text(Strings.photoRemoveTitle), findsOneWidget);
          expect(find.byType(PencilNoteDialog), findsOneWidget);
          expect(find.byType(AlertDialog), findsNothing);
          expect(
            find.text(
              pictures ? Strings.photoRemoveBody : Strings.photoRemoveBodyAlone,
            ),
            findsOneWidget,
          );
          final cancel = find.widgetWithText(PencilButton, Strings.photoCancel);
          expectAnswers(
            tester,
            red: Strings.photoCancel,
            white: Strings.photoRemoveConfirm,
            no: Strings.photoCancel,
          );
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(cancel);
          await tester.pumpAndSettle();
          await tester.tap(cancel);
          await tester.pumpAndSettle();
          expect(find.text(Strings.photoRemoveTitle), findsNothing);
        },
      );
    }
  });

  testWidgets('the remove question promises no picture that is not there', (
    tester,
  ) async {
    AppConfig.debugCatalogPictures = true;
    addTearDown(() => AppConfig.debugCatalogPictures = null);
    final world = World(
      entries: {
        'alpha': CollectionEntry(
          mark: Mark.owned,
          added: DateTime(2026, 12, 1),
          photo: 'photos/alpha.png',
          photoAt: 1,
        ),
      },
    );
    await pumpDetail(tester, 'alpha', world: world);
    await tester.scrollUntilVisible(
      remove,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(remove);
    await tester.pumpAndSettle();
    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(find.text(Strings.photoRemoveBodyAlone), findsOneWidget);
    expect(find.text(Strings.photoRemoveBody), findsNothing);
  });
}
