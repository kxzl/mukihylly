import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/backup_status.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/owned_since.dart';
import 'package:mukihylly/ui/capture_scope.dart';

import 'fake_camera_gateway.dart';
import 'fake_catalog.dart';
import 'fake_pack.dart' hide tinyPng;
import 'fake_pipeline.dart';
import 'stand_in_mug.dart';

const _first = [
  'Quiet', 'Amber', 'Misty', 'Copper', 'Little', 'Windy', 'Silver', 'Mossy', //
  'Early', 'Salty',
];
const _second = [
  'Harbour', 'Lantern', 'Meadow', 'Rowing Boat', 'Orchard', 'Lighthouse', //
  'Bakery', 'Birch',
];

/// The series of [wideCatalog]: ten mugs each, but fifteen in
/// [bigSeries] and five in the last.
const wideSeries = [
  'Harbour Mornings', 'Forest Walks', 'Winter Days', 'Garden Gate', //
  'Night Train', 'Market Square', 'Island Summer', 'Rainy Days',
];

const bigSeries = 'Island Summer';

String wideName(int i) => '${_first[i % 10]} ${_second[i ~/ 10]}';

/// Eighty invented mugs, `m0` to `m79`. [names] renames the first ones.
Catalog wideCatalog([List<String> names = const []]) => Catalog.fromJson({
  'version': 1,
  'mugs': [
    for (var i = 0; i < 80; i++)
      {
        'id': 'm$i',
        'name': i < names.length ? names[i] : wideName(i),
        'year': 1990 + i % 35,
        'series': wideSeries[i > 74 ? 6 : i ~/ 10],
      },
  ],
});

/// Every third mug first, so each series has both owned and missing mugs.
Iterable<int> _ownedOrder() sync* {
  for (var step = 0; step < 4; step++) {
    for (var i = step; i < 80; i += 4) {
      yield i;
    }
  }
}

Map<String, CollectionEntry> wideEntries(int owned) => {
  for (final i in _ownedOrder().take(owned))
    'm$i': CollectionEntry(
      mark: Mark.owned,
      added: DateTime(2026, 11, 1 + i % 28),
      value: 200.0 + i,
      currency: 'NOK',
      note: i == 0
          ? 'A present from grandma, bought at the ferry harbour the summer '
                'we painted the boathouse. The handle has a tiny chip, but it '
                'is still the one everybody asks for at breakfast.'
          : null,
      since: const OwnedSince.app(),
    ),
};

/// Says every photo is `m1`, a mug that [wideEntries] leaves out up to 20.
class _Matcher implements MugMatcher {
  @override
  Future<MatchResult> match(Uint8List cutout) async => const MatchResult(
    top: [MatchCandidate('m1', 0.97), MatchCandidate('m5', 0.4)],
    autoAdd: true,
  );

  @override
  Future<void> dispose() async {}
}

/// The viewfinder shows a drawn mug on a drawn table. With [answers] false the
/// phone never opens the camera, so the page stays at "getting ready".
class WideCamera extends FakeCameraGateway {
  WideCamera(this.mug, {this.answers = true});

  final Uint8List? mug;
  final bool answers;

  @override
  Future<void> open() async {
    if (!answers) await Completer<void>().future;
    await super.open();
  }

  @override
  Widget buildPreview() => ColoredBox(
    color: const Color(0xFFC9A57A),
    child: Center(
      child: FractionallySizedBox(
        widthFactor: 0.8,
        child: mug == null ? const Placeholder() : Image.memory(mug!),
      ),
    ),
  );
}

/// The whole app with [owned] of [wideCatalog]'s mugs. [pictures] draws the
/// mugs (slow, for screenshots); without it they are the app's own
/// placeholders.
Future<Widget> wideApp(
  WidgetTester tester, {
  int owned = 20,
  UiSize size = UiSize.normal,
  ThemeSetting theme = ThemeSetting.light,
  bool pictures = false,
  bool answers = true,
  String scenery = 'pencil-harbour-morning',
  WideCamera? camera,
  List<String> names = const [],
  Key? key,
}) async {
  addTearDown(() => L10n.setLanguage('en'));
  final store = fakeCollection(
    settings: AppSettings(
      language: 'en',
      theme: theme,
      uiSize: size,
      currency: DisplayCurrency.values.firstWhere((c) => c.code == 'NOK'),
      scenery: scenery,
    ),
    entries: wideEntries(owned),
  );
  final docs = Directory.systemTemp.createTempSync('wide-app');
  addTearDown(() => docs.deleteSync(recursive: true));
  final pics = <String, Uint8List>{};
  if (pictures) {
    await tester.runAsync(() async {
      for (var i = 0; i < 12; i++) {
        pics['$i'] = await standInMug(i);
      }
    });
    for (var i = 0; i < 80; i++) {
      pics['m$i'] = pics['${i % 12}']!;
    }
  }
  final refresh = FakeRefresh();
  final status = BackupStatus();
  final shown = camera ?? WideCamera(pics['m1'], answers: answers);
  return RepaintBoundary(
    key: key,
    child: MukihyllyApp(
      repository: fakeRepository(catalog: wideCatalog(names)),
      collection: store,
      matcher: _Matcher(),
      backup: BackupService(
        store: store,
        documents: () async => docs,
        temp: () async => docs,
        status: status,
      ),
      backupStatus: status,
      capture: CaptureServices(
        photos: PhotoStore(docs),
        pipeline: FakePipeline(
          result: PhotoReady(pics['m1'] ?? tinyPng(), cutout: true),
        ),
        camera: () => shown,
      ),
      images: pictures
          ? ShotPictures(
              pack: ImagePackRepository(
                documents: () async => docs,
                refresh: refresh,
              ),
              refresh: refresh,
              pics: pics,
            )
          : null,
    ),
  );
}
