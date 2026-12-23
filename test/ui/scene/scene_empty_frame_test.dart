import 'dart:async';
import 'dart:convert';
import 'dart:math';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/scene_art_source.dart';
import 'package:mukihylly/logic/scene_pick.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/collection_scope.dart';
import 'package:mukihylly/ui/scene/scene_diorama.dart';
import 'package:mukihylly/ui/scene/scene_precache.dart';
import 'package:mukihylly/ui/scene_scope.dart';

import '../../helpers/fake_catalog.dart';

/// The outlined panel at the top of a book page (`_Wall`) is always drawn, so
/// a page whose scene has not come shows an empty frame. These tests hold and
/// break the loads and check that the frame always ends up with its picture.

final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==',
);

/// The real scene list with stand-in pictures, held or broken by the test.
class _Bundle extends CachingAssetBundle {
  final Completer<void> gate = Completer();
  bool brokenPictures = false;
  bool brokenList = false;

  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage(<String, Object>{})!;
    }
    if (key == sceneListAsset) {
      if (brokenList) throw FlutterError('broken $key');
      return rootBundle.load(key);
    }
    await gate.future;
    if (brokenPictures) throw FlutterError('broken $key');
    return ByteData.sublistView(_png);
  }
}

/// How many scene pictures (not the shadow masks) are on screen.
int shown(WidgetTester tester) => find
    .descendant(of: find.byType(SceneDiorama), matching: find.byType(RawImage))
    .evaluate()
    .where(
      (e) =>
          (e.widget as RawImage).image != null &&
          e.findAncestorWidgetOfExactType<StandUpShadow>() == null,
    )
    .length;

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Widget _page(String key) => BookPage(
  key: ValueKey(key),
  pageKey: key,
  crease: BookCrease.short,
  slivers: const [SliverToBoxAdapter(child: SizedBox(height: 10))],
);

void main() {
  final navigator = GlobalKey<NavigatorState>();

  setUp(() {
    ScenePrecache.clear();
    imageCache.clear();
    imageCache.clearLiveImages();
  });

  Future<void> open(
    WidgetTester tester,
    _Bundle bundle,
    String scene, {
    double width = 360,
    bool dark = false,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      DefaultAssetBundle(
        bundle: bundle,
        child: CollectionScope(
          store: fakeCollection(settings: AppSettings(scenery: scene)),
          child: SceneScope(
            session: SceneSession(random: Random(1)),
            child: MaterialApp(
              navigatorKey: navigator,
              theme: dark ? AppTheme.dark : AppTheme.light,
              home: _page('settings'),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> goAndComeBack(WidgetTester tester) async {
    unawaited(
      navigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const SizedBox.expand()),
      ),
    );
    await settle(tester);
    navigator.currentState!.pop();
    await settle(tester);
  }

  for (final (scene, layers) in [
    ('pencil-starry-verandah', 6),
    ('pencil-northern-lights', null),
    ('ink-sea-rocks', null),
  ]) {
    for (final width in [360.0, 411.0]) {
      for (final dark in [false, true]) {
        testWidgets('$scene at $width, ${dark ? 'evening' : 'day'}: a held '
            'load is an empty frame, its release always the picture', (
          tester,
        ) async {
          final bundle = _Bundle();
          await open(tester, bundle, scene, width: width, dark: dark);
          expect(shown(tester), 0);
          // However long it takes.
          await tester.pump(const Duration(minutes: 5));
          expect(shown(tester), 0);
          bundle.gate.complete();
          await settle(tester);
          expect(shown(tester), layers ?? greaterThan(2));
        });
      }
    }
  }

  testWidgets('pictures that failed come when the page is come back to', (
    tester,
  ) async {
    final bundle = _Bundle()
      ..gate.complete()
      ..brokenPictures = true;
    await open(tester, bundle, 'pencil-starry-verandah');
    expect(shown(tester), 0);
    bundle.brokenPictures = false;
    await goAndComeBack(tester);
    expect(shown(tester), 6);
  });

  testWidgets('pictures that failed come on the next page', (tester) async {
    final bundle = _Bundle()
      ..gate.complete()
      ..brokenPictures = true;
    await open(tester, bundle, 'pencil-starry-verandah');
    bundle.brokenPictures = false;
    unawaited(
      navigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => _page('scenery')),
      ),
    );
    await settle(tester);
    expect(shown(tester), 6);
  });

  testWidgets('a scene list that failed comes when the page is come back to', (
    tester,
  ) async {
    final bundle = _Bundle()
      ..gate.complete()
      ..brokenList = true;
    await open(tester, bundle, 'pencil-starry-verandah');
    expect(shown(tester), 0);
    bundle.brokenList = false;
    await goAndComeBack(tester);
    expect(shown(tester), 6);
  });

  testWidgets('a scene list that failed comes on the next page', (
    tester,
  ) async {
    final bundle = _Bundle()
      ..gate.complete()
      ..brokenList = true;
    await open(tester, bundle, 'pencil-starry-verandah');
    bundle.brokenList = false;
    unawaited(
      navigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => _page('scenery')),
      ),
    );
    await settle(tester);
    expect(shown(tester), 6);
  });
}
