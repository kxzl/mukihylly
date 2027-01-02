import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'data/backup_service.dart';
import 'data/backup_status.dart';
import 'data/folder_copy.dart';
import 'data/camera_gateway.dart';
import 'data/capture_diagnostics.dart';
import 'data/catalog_refresh.dart';
import 'data/catalog_repository.dart';
import 'data/clean_photo.dart';
import 'data/image_pack_repository.dart';
import 'data/scene_pack_repository.dart';
import 'data/recognition_repository.dart';
import 'data/collection_store.dart';
import 'data/fake_frames_gateway.dart';
import 'data/fake_mug_matcher.dart';
import 'data/fake_subject_segmenter.dart';
import 'data/mlkit_subject_segmenter.dart';
import 'data/outbox.dart';
import 'data/phone_settings.dart';
import 'data/photo_encoder.dart';
import 'data/photo_janitor.dart';
import 'data/photo_migrator.dart';
import 'data/photo_pipeline.dart';
import 'data/photo_store.dart';
import 'data/tflite_mug_matcher.dart';
import 'logic/mug_matcher.dart';
import 'logic/subject_segmenter.dart';
import 'ui/capture_scope.dart';
import 'ui/motion/full_motion.dart';
import 'data/picked_files.dart';
import 'data/review_gateway.dart';
import 'data/share_picture.dart';
import 'data/treat_store.dart';
import 'font_licenses.dart';
import 'ui/pencil/pencil_grain.dart';
import 'ui/scene/scene_precache.dart';

Future<void> main() async {
  AppBinding();
  // The font licences for the licence page. Reads nothing until it opens.
  registerFontLicenses();
  // The pencil kit's paper grain tile, made in an isolate. Until it is ready
  // the kit draws plain paper, then repaints once.
  unawaited(PencilGrain.ensure());
  final repository = CatalogRepository.fromConfig();
  // The repository never throws: a failure ends up in its state.
  unawaited(repository.load());
  // Reads the stored manifest, so the image kill switch holds with no network.
  final refresh = CatalogRefresh.fromConfig(repository);
  unawaited(refresh.restore());
  // Reads the version of the pack on the phone. Never throws.
  final imagePack = ImagePackRepository.fromConfig(refresh);
  unawaited(imagePack.restore());
  // Reads which quick scan files are on the phone. Never throws.
  final recognitionFiles = RecognitionRepository.fromConfig(refresh);
  unawaited(recognitionFiles.restore());
  // Lists the scenes of the scene pack on the phone (a few small file reads,
  // never throws). Awaited with the collection below, so the first scene pick
  // can choose a pack scene.
  final scenePack = ScenePackRepository.fromConfig(refresh);
  final scenesRead = scenePack.restore();
  // A small file read that never throws: a missing or bad file gives defaults.
  // It is awaited so the first frame already has the theme and the marks. The
  // documents folder is asked at the same time: the shelf needs it to find
  // the user's photos.
  final collection = CollectionStore.fromConfig();
  // So the first frame already has the right look.
  final contrastRead = readPhoneContrastText();
  final documents = await getApplicationDocumentsDirectory();
  // Copies of picked files that an earlier run or version left in the cache.
  unawaited(sweepPickedCopies());
  // The picture the last run shared with another app.
  unawaited(sweepSharePicture());
  // Copies made for sending that a killed app left.
  unawaited(sweepCleanPhotos());
  // An import cut off half way (the app was killed) is finished or undone
  // before the collection is read. Usually only checks that a file is absent.
  await BackupService.recoverImport(documents);
  await collection.load();
  await scenesRead;
  await contrastRead;
  // The scene Home opens on starts decoding now, while the app builds. The
  // app's scene pick gets a random source from the same seed, so it picks
  // the scene warmed here. The splash is not held (`startHold` is zero):
  // Home's first frame shows paper, and the whole scene stands up as a
  // pop-up page when it is ready (`SceneWhenReady`).
  final sceneSeed = Random().nextInt(1 << 32);
  final view = WidgetsBinding.instance.platformDispatcher.implicitView;
  if (view != null) {
    final warm = ScenePrecache.warmStart(
      settings: collection.value.settings,
      random: Random(sceneSeed),
      view: view,
    );
    if (ScenePrecache.startHold > Duration.zero) {
      final binding = WidgetsBinding.instance;
      unawaited(
        ScenePrecache.holdFirstFrame(
          warm,
          cap: ScenePrecache.startHold,
          defer: binding.deferFirstFrame,
          allow: binding.allowFirstFrame,
        ),
      );
    } else {
      unawaited(warm);
    }
  }
  // Deletes the photo file of a mug whose mark is removed (after the Undo time).
  PhotoJanitor(collection: collection, photos: PhotoStore(documents)).start();
  // Own photos are WebP where the phone can make it (Android).
  final photoStore = PhotoStore(documents, encoder: _photoEncoder());
  final migrator = PhotoMigrator(
    collection: collection,
    photos: photoStore,
    failures: ConversionFailures(
      File('${documents.path}/photo_convert_failed.json'),
    ),
  );
  // What the app remembers about backups: a small file next to user_data.json
  // that no backup rule includes. Never throws.
  final backupStatus = BackupStatus(
    file: File('${documents.path}/${BackupStatus.fileName}'),
  );
  await backupStatus.load();
  final backup = BackupService.fromConfig(
    collection,
    migrator: migrator,
    status: backupStatus,
  );
  runApp(
    MukihyllyApp(
      repository: repository,
      backup: backup,
      backupStatus: backupStatus,
      autoCopy: AutoCopyService(
        backup: backup,
        status: backupStatus,
        platform: Platform.isAndroid
            ? const ChannelFolderCopy()
            : const NoFolderCopy(),
      ),
      collection: collection,
      refresh: refresh,
      treat: TreatStore(
        collection: collection,
        reviews: StoreReviewGateway.forThisPhone(),
      ),
      imagePack: imagePack,
      scenePack: scenePack,
      recognitionFiles: recognitionFiles,
      random: Random(sceneSeed),
      capture: _captureServices(documents, photoStore, migrator),
      matcher: _fakeMatcher ? _fake(repository) : null,
      loadMatcher: _fakeMatcher || !(Platform.isAndroid || Platform.isIOS)
          ? null
          : () => TfliteMugMatcher.ifInstalled(documents),
    ),
  );
  // Moves the PNG photos of earlier versions to WebP, one at a time, once the
  // first frame is out. Never throws.
  unawaited(WidgetsBinding.instance.endOfFrame.then((_) => migrator.run()));
  // Deletes an unsent text or photo that is too old. Never throws.
  unawaited(WidgetsBinding.instance.endOfFrame.then((_) => Outbox.app.sweep()));
  // Waits for the first frame, never throws, and runs at most once a day.
  refresh.checkAfterFirstFrame();
}

/// The WebP encoder of this phone, or null where there is none.
PhotoEncoder? _photoEncoder() =>
    Platform.isAndroid ? const ChannelPhotoEncoder() : null;

/// True in a debug build started with `--dart-define=MATCHER=fake`: a fake
/// matcher that picks mugs from the catalog, to try the scan screen without
/// the model.
const bool _fakeMatcher =
    kDebugMode && String.fromEnvironment('MATCHER') == 'fake';

/// True in a debug build started with `--dart-define=SEGMENTER=fake` (or
/// `MATCHER=fake`): a fake cut-out, since an emulator cannot download the
/// Google model. It works with the real matcher too.
const bool _fakeSegmenter =
    kDebugMode &&
    (String.fromEnvironment('SEGMENTER') == 'fake' ||
        String.fromEnvironment('MATCHER') == 'fake');

/// True in a debug build started with `--dart-define=FRAMES=fake`: the camera
/// is a set of picture files streamed as frames (see [FakeFramesGateway]), so
/// the live scan can run on an emulator. The folder is `FRAMES_DIR`, else
/// `fake-frames` in the app's documents folder (`tools/push_frames.sh` fills it).
/// `FRAMES_SHOW_MS` (default 3000) is how long each picture stays.
const bool _fakeFrames =
    kDebugMode && String.fromEnvironment('FRAMES') == 'fake';

/// The camera, cutout and photo storage. Creating them touches nothing: the
/// camera opens and the segmenter loads only on the "my photo" screen.
CaptureServices _captureServices(
  Directory documents,
  PhotoStore photos,
  PhotoMigrator migrator,
) {
  // The readout of a debug build or a phone test build (see
  // kCaptureDiagnostics); a normal release build has none.
  final diagnostics = kCaptureDiagnostics ? CaptureDiagnostics() : null;
  return CaptureServices(
    photos: photos,
    migrator: migrator,
    pipeline: PhotoPipeline(
      _fakeSegmenter
          ? const FakeSubjectSegmenter()
          : Platform.isAndroid
          ? MlKitSubjectSegmenter()
          : const NoSegmenter(),
      diagnostics: diagnostics,
    ),
    camera: () => _fakeFrames
        ? FakeFramesGateway(
            Directory(
              const String.fromEnvironment('FRAMES_DIR').isNotEmpty
                  ? const String.fromEnvironment('FRAMES_DIR')
                  : '${documents.path}/fake-frames',
            ),
            showFor: const Duration(
              milliseconds: int.fromEnvironment(
                'FRAMES_SHOW_MS',
                defaultValue: 3000,
              ),
            ),
          )
        : PluginCameraGateway(diagnostics: diagnostics),
    catalogCamera: _fakeFrames
        ? null
        : () => PluginCameraGateway.catalogPhoto(diagnostics: diagnostics),
    diagnostics: diagnostics,
  );
}

/// The matcher of a debug build started with `--dart-define=MATCHER=fake`.
/// The real one is made, and made again after a download, by the app.
MugMatcher _fake(CatalogRepository repository) => FakeMugMatcher(
  () => [for (final m in repository.value.catalog?.mugs ?? const []) m.id],
);
