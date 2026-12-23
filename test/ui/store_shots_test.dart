import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/backup_size.dart';
import 'package:mukihylly/data/backup_status.dart';
import 'package:mukihylly/data/folder_copy.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/owned_since.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/routes.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/fake_camera_gateway.dart';
import '../helpers/fake_catalog.dart';
import '../helpers/fake_pack.dart';
import '../helpers/fake_pipeline.dart';
import '../helpers/stand_in_mug.dart';

/// The phone screenshots of the Google Play listing, 1080 x 1920 (9:16). Every
/// mug name and picture is invented here or drawn by `helpers/stand_in_mug.dart`:
/// no real mug picture and no Moomin art. Only runs when `STORE_SHOTS` names a
/// folder (`tools/store-art/README.md`):
///
///     STORE_SHOTS=/some/folder flutter test test/ui/store_shots_test.dart
///
/// `STORE_LANG=nb` takes the Norwegian set.

/// id, English name, Norwegian name, year, series (0 to 2).
const _mugs = [
  ('h0', 'Morning Ferry', 'Morgenferge', 2019, 0),
  ('h1', 'Rope and Anchor', 'Tau og anker', 2020, 0),
  ('h2', 'Lighthouse Keeper', 'Fyrvokteren', 2021, 0),
  ('h3', 'Low Tide', 'Fjære sjø', 2022, 0),
  ('h4', 'Old Boathouse', 'Det gamle naustet', 2023, 0),
  ('h5', 'Last Boat Home', 'Siste båt hjem', 2024, 0),
  ('b0', 'Fern Path', 'Bregnestien', 2018, 1),
  ('b1', 'Cloudberry Bog', 'Multemyra', 2020, 1),
  ('b2', 'Spruce Shade', 'Granskyggen', 2022, 1),
  ('w0', 'First Frost', 'Første frost', 2021, 2),
  ('w1', 'Kick Sled', 'Sparken', 2023, 2),
  ('w2', 'Lantern Night', 'Lyktekveld', 2025, 2),
];

const _series = [
  ('Harbour Mornings', 'Havnemorgen'),
  ('Forest Walks', 'Skogsturer'),
  ('Winter Days', 'Vinterdager'),
];

Catalog _catalog() => Catalog.fromJson({
  'version': 1,
  'mugs': [
    for (final (id, name, nb, year, series) in _mugs)
      {
        'id': id,
        'name': name,
        'name_nb': nb,
        'year': year,
        'series': _series[series].$1,
        'series_nb': _series[series].$2,
      },
  ],
});

CollectionEntry _owned({
  int more = 0,
  String? note,
  double? value,
  int? since,
}) => CollectionEntry(
  mark: Mark.owned,
  added: DateTime(2026, 12, 1),
  duplicates: more,
  note: note,
  value: value,
  currency: 'NOK',
  since: since == null ? const OwnedSince.app() : OwnedSince.inYear(since),
);

Map<String, CollectionEntry> _entries(bool nb) => {
  'h0': _owned(
    value: 350,
    since: 2019,
    note: nb ? 'Gave fra mormor.' : 'A present from grandma.',
  ),
  'h1': _owned(value: 250, since: 2020),
  'h2': _owned(more: 1, value: 300, since: 2021),
  'h4': _owned(value: 200),
  'b0': _owned(value: 400, since: 2018),
  'b1': _owned(value: 250),
  'w0': _owned(value: 300, since: 2022),
  'w2': _owned(value: 450),
  'h3': CollectionEntry(mark: Mark.wishlist, added: DateTime(2026, 12, 1)),
  'w1': CollectionEntry(mark: Mark.wishlist, added: DateTime(2026, 12, 1)),
};

/// A phone that can copy to a folder, so that row is on the page.
class _Folder extends NoFolderCopy {
  @override
  bool get supported => true;
}

/// Says every photo is the Lighthouse Keeper.
class _Matcher implements MugMatcher {
  @override
  Future<MatchResult> match(Uint8List cutout) async => const MatchResult(
    top: [MatchCandidate('h3', 0.97), MatchCandidate('h1', 0.4)],
    autoAdd: true,
  );

  @override
  Future<void> dispose() async {}
}

/// The viewfinder shows a drawn mug on a drawn table.
class _TableCamera extends FakeCameraGateway {
  _TableCamera(this.mug);

  final Uint8List mug;

  @override
  Widget buildPreview() => ColoredBox(
    color: const Color(0xFFC9A57A),
    child: Center(
      child: FractionallySizedBox(widthFactor: 0.8, child: Image.memory(mug)),
    ),
  );
}

void main() {
  final out = Platform.environment['STORE_SHOTS'];
  final language = Platform.environment['STORE_LANG'] ?? 'en';
  final skip = out == null
      ? 'set STORE_SHOTS to a folder to write the screenshots'
      : null;
  setUpAll(loadBundledFonts);

  void shot(
    String name,
    String route, {
    Future<void> Function(WidgetTester tester)? after,
  }) => testWidgets(name, skip: skip != null, (tester) async {
    tester.view
      ..physicalSize = const Size(1080, 1920)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    addTearDown(() => L10n.setLanguage('en'));
    final store = fakeCollection(
      settings: AppSettings(
        language: language,
        theme: ThemeSetting.light,
        currency: DisplayCurrency.values.firstWhere((c) => c.code == 'NOK'),
        scenery: 'pencil-harbour-morning',
      ),
      entries: _entries(language == 'nb'),
    );
    final docs = Directory.systemTemp.createTempSync('store-shots');
    addTearDown(() => docs.deleteSync(recursive: true));
    final pics = <String, Uint8List>{};
    await tester.runAsync(() async {
      for (var i = 0; i < _mugs.length; i++) {
        pics[_mugs[i].$1] = await standInMug(i);
      }
    });
    final refresh = FakeRefresh();
    final key = GlobalKey();
    final status = BackupStatus();
    final backup = BackupService(
      store: store,
      documents: () async => docs,
      temp: () async => docs,
      status: status,
    );
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MukihyllyApp(
          repository: fakeRepository(catalog: _catalog()),
          collection: store,
          matcher: _Matcher(),
          backup: backup,
          backupStatus: status,
          autoCopy: AutoCopyService(
            backup: backup,
            status: status,
            platform: _Folder(),
          ),
          measureBackupSize: () async =>
              const BackupSize(bytes: 340000, photos: 3, legacyPhotos: 0),
          capture: CaptureServices(
            photos: PhotoStore(docs),
            pipeline: FakePipeline(
              result: PhotoReady(pics['h3']!, cutout: true),
            ),
            camera: () => _TableCamera(pics['h3']!),
          ),
          images: ShotPictures(
            pack: ImagePackRepository(
              documents: () async => docs,
              refresh: refresh,
            ),
            refresh: refresh,
            pics: pics,
          ),
        ),
      ),
    );
    Future<void> settle() async {
      await tester.pumpAndSettle();
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await tester.pumpAndSettle();
      }
    }

    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushReplacementNamed(route);
    await settle();
    if (after != null) {
      await after(tester);
      await settle();
    }
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$out/$name-$language.png')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(data!.buffer.asUint8List());
    });
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 20));
    await tester.pumpAndSettle();
  });

  shot('1-my-mugs', AppRoutes.shelf);
  shot(
    '2-camera',
    AppRoutes.shelf,
    after: (tester) async {
      await tester.tap(find.text(Strings.addChoiceTitle));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('add-camera')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('shutter')));
      await tester.pump();
    },
  );
  shot('3-mug', AppRoutes.mug('h0'));
  shot('4-series', AppRoutes.series('Harbour Mornings'));
  shot('5-missing', AppRoutes.missing);
  shot(
    '6-find',
    AppRoutes.find,
    after: (tester) async {
      await tester.enterText(
        find.byType(EditableText),
        language == 'nb' ? 'en' : 'er',
      );
      FocusManager.instance.primaryFocus?.unfocus();
    },
  );
  shot('7-overview', AppRoutes.overview);
  shot('8-keep-safe', AppRoutes.safe);
}
