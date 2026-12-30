import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/owned_since.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/fake_camera_gateway.dart';
import '../helpers/fake_catalog.dart';
import '../helpers/fake_pack.dart';
import '../helpers/fake_pipeline.dart';
import '../helpers/readme_mugs.dart';
import '../helpers/stand_in_mug.dart' show ShotPictures;

/// Writes the raw pictures of the README: stills (`stills/<name>.png`) and
/// frames of short moments (`<moment>/<n>-<ms>.png`, shown for `<ms>`), from
/// the real app on a 360 x 780 dp phone. The mugs are invented and drawn in
/// `helpers/readme_mugs.dart`: no real mug and no Moomin art is in a picture.
/// `tools/readme/build.sh` runs this and makes the pictures of `docs/readme/`.
/// Only runs when `README_FRAMES` names a folder:
///
///     README_FRAMES=/some/folder flutter test test/ui/readme_frames_test.dart
void main() {
  final out = Platform.environment['README_FRAMES'];
  final skip = out == null;
  setUpAll(loadBundledFonts);

  Future<_Phone> start(
    WidgetTester tester, {
    String route = AppRoutes.shelf,
    String scene = 'pencil-harbour-morning',
    String language = 'en',
    bool dark = false,
    UiSize size = UiSize.normal,
    Set<String> without = const {},
  }) => _Phone.start(
    tester,
    out!,
    route,
    AppSettings(
      language: language,
      theme: dark ? ThemeSetting.dark : ThemeSetting.light,
      uiSize: size,
      currency: language == 'nb' ? DisplayCurrency.nok : DisplayCurrency.eur,
      scenery: scene,
      // Every scene can be picked, and no note about new ones shows.
      unlockedScenes: const [
        'pencil-midsummer-night',
        'pencil-bonfire-shore',
        'pencil-midsummer-meadow',
      ],
      treatUnlocked: true,
      treatMessageShown: true,
    ),
    without,
  );

  void still(
    String name,
    String route, {
    String scene = 'pencil-harbour-morning',
    String language = 'en',
    bool dark = false,
    UiSize size = UiSize.normal,
    Future<void> Function(_Phone phone)? after,
  }) => testWidgets('still: $name', skip: skip, (tester) async {
    final phone = await start(
      tester,
      route: route,
      scene: scene,
      language: language,
      dark: dark,
      size: size,
    );
    await after?.call(phone);
    await phone.settle();
    await phone.still(name);
    await phone.end();
  });

  still('shelf', AppRoutes.shelf);
  still('night', AppRoutes.shelf, scene: 'pencil-northern-lights', dark: true);
  still('series', AppRoutes.series(readmeSeries), scene: 'pencil-sea-rocks');
  still('mug', AppRoutes.mug('h2'));
  still('overview', AppRoutes.overview, scene: 'pencil-meadow-day');
  still('missing', AppRoutes.missing, scene: 'pencil-midsummer-meadow');
  still('settings', AppRoutes.settings);
  still('settings-large', AppRoutes.settings, size: UiSize.extraLarge);
  still('camera', AppRoutes.shelf, after: (phone) => phone.toCamera());
  for (final (language, scene) in [
    ('nb', 'pencil-snowy-yard'),
    ('sv', 'pencil-midsummer-meadow'),
    ('fi', 'pencil-kitchen-table'),
  ]) {
    still('shelf-$language', AppRoutes.shelf, language: language, scene: scene);
  }

  // One picture per scene; `picture.py` lets each melt into the next.
  for (final (i, (scene, dark)) in const [
    ('pencil-harbour-morning', false),
    ('pencil-midsummer-meadow', false),
    ('pencil-bonfire-shore', false),
    ('pencil-starry-verandah', true),
    ('pencil-northern-lights', true),
    ('pencil-snowy-yard', false),
  ].indexed) {
    still('scene-$i', AppRoutes.shelf, scene: scene, dark: dark);
  }

  // The app's own paper button, for the link to GitHub Sponsors.
  for (final dark in [false, true]) {
    final name = dark ? 'sponsor-dark' : 'sponsor';
    testWidgets('button: $name', skip: skip, (tester) async {
      tester.view.devicePixelRatio = _Phone._scale;
      addTearDown(tester.view.reset);
      await tester.runAsync(PencilGrain.ensure);
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? AppTheme.dark : AppTheme.light,
          home: Center(
            child: RepaintBoundary(
              key: key,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.s),
                child: Material(
                  type: MaterialType.transparency,
                  child: PencilButton(
                    label: Strings.sponsorsBecome,
                    glyph: PencilGlyph.wishlistFilled,
                    onPressed: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _save(tester, key, '$out/stills/$name.png');
    });
  }

  testWidgets('turn: the pages between the tabs', skip: skip, (tester) async {
    final phone = await start(tester);
    final tabs = [Strings.tabMissing, Strings.navOverview, Strings.tabShelf];
    Finder tab(String name) => find.byKey(ValueKey('tab-icon-$name'));
    for (final name in tabs) {
      await tester.tap(tab(name));
      await phone.settle();
    }
    phone.record('turn');
    await phone.hold(1200);
    for (final name in tabs) {
      await phone.tap(tab(name));
      await phone.play(1100);
      await phone.hold(1100);
    }
    await phone.end();
  });

  testWidgets('add: the camera knows the mug', skip: skip, (tester) async {
    final phone = await start(tester, without: {'h2'});
    phone.record('add');
    await phone.hold(1000);
    await phone.tap(find.text(Strings.addChoiceTitle).first);
    await phone.play(500);
    await phone.hold(700);
    await phone.tap(find.byKey(const ValueKey('add-camera')));
    await phone.play(700);
    await phone.hold(700);
    await phone.tap(find.byKey(const ValueKey('shutter')));
    await phone.play(700);
    await phone.hold(2000);
    await phone.tap(
      find
          .byWidgetPredicate(
            (w) => switch (w.key) {
              ValueKey(:final String value) => value.startsWith('scan-choice-'),
              _ => false,
            },
          )
          .first,
    );
    await phone.play(700);
    await phone.hold(800);
    await phone.tap(find.byKey(const ValueKey('scan-done')));
    await phone.play(900);
    await phone.hold(900);
    await phone.tap(find.byKey(const ValueKey('scan-summary-close')));
    await phone.play(1100);
    await phone.hold(2200);
    await phone.end();
  });

  testWidgets('fill: the gaps fill up', skip: skip, (tester) async {
    final phone = await start(
      tester,
      route: AppRoutes.series(readmeSeries),
      scene: 'pencil-sea-rocks',
      without: {'h3', 'h5'},
    );
    phone.record('fill');
    await phone.hold(1200);
    for (final id in ['h3', 'h5']) {
      await phone.tap(find.byKey(ValueKey(id)));
      await phone.play(400);
      await phone.hold(1000);
      await phone.tap(find.byKey(const ValueKey('card-have')));
      await phone.play(1100);
      await phone.hold(900);
    }
    await phone.hold(1300);
    await phone.end();
  });
}

Future<ui.Image> _imageOf(GlobalKey key, [double scale = _Phone._scale]) =>
    (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(
      pixelRatio: scale,
    );

Future<void> _save(WidgetTester tester, GlobalKey key, String path) =>
    tester.runAsync(() async {
      final data = await (await _imageOf(key))
          .toByteData(format: ui.ImageByteFormat.png);
      File(path)
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(data!.buffer.asUint8List());
    });

CollectionEntry _own({int more = 0, String? note, double? value, int? since}) =>
    CollectionEntry(
      mark: Mark.owned,
      added: DateTime(2026, 12, 1),
      duplicates: more,
      note: note,
      value: value,
      currency: 'EUR',
      since: since == null ? const OwnedSince.app() : OwnedSince.inYear(since),
    );

Map<String, CollectionEntry> _mine() => {
  'h0': _own(since: 2019),
  'h1': _own(since: 2020),
  'h2': _own(value: 30, since: 2021, note: 'A present from grandma.'),
  'h4': _own(),
  'b0': _own(value: 60, since: 2018),
  'b1': _own(more: 1),
  'w0': _own(since: 2022),
  'w2': _own(),
  'h3': CollectionEntry(mark: Mark.wishlist, added: DateTime(2026, 12, 1)),
};

/// Says every photo is the Lighthouse Keeper.
class _Matcher implements MugMatcher {
  @override
  Future<MatchResult> match(Uint8List cutout) async => const MatchResult(
    top: [MatchCandidate('h2', 0.97), MatchCandidate('h1', 0.4)],
    autoAdd: true,
  );

  @override
  Future<void> dispose() async {}
}

/// The viewfinder shows a drawn mug on a drawn table.
class _TableCamera extends FakeCameraGateway {
  _TableCamera(this.table);

  final ui.Image table;

  // The whole screen, so the mug stands in the outline.
  @override
  double get previewAspect => 360 / 780;

  @override
  Widget buildPreview() => RawImage(image: table, fit: BoxFit.cover);
}

/// The app on a phone, and the recorder of its pictures.
class _Phone {
  _Phone._(this.tester, this.out, this._key, this._dot);

  static const double _scale = 2;

  /// Frames are shown smaller than stills, and there are hundreds.
  static const double _movingScale = 1.5;

  /// The app's own time between two frames, and how long a frame is shown:
  /// the moments play at a calm 60 % of the real speed.
  static const int _step = 20;
  static const int _shown = 33;

  final WidgetTester tester;
  final String out;
  final GlobalKey _key;

  /// Where the finger is and how much of its mark shows.
  final ValueNotifier<(Offset, double)> _dot;

  Directory? _dir;
  Uint8List? _last;
  int _lastMs = 0;
  int _n = 0;
  int _fade = 0;

  static Future<_Phone> start(
    WidgetTester tester,
    String out,
    String route,
    AppSettings settings,
    Set<String> without,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 780) * _scale
      ..devicePixelRatio = _scale;
    addTearDown(tester.view.reset);
    addTearDown(() => L10n.setLanguage('en'));
    final docs = Directory.systemTemp.createTempSync('readme-shots');
    addTearDown(() => docs.deleteSync(recursive: true));
    final pics = <String, Uint8List>{};
    late final ui.Image table;
    late final Uint8List seen;
    await tester.runAsync(() async {
      await PencilGrain.ensure();
      for (final id in readmeMugIds) {
        pics[id] = await drawReadmeMug(id);
      }
      seen = await drawReadmeMug('h2', cutout: false);
      final codec = await ui.instantiateImageCodec(await drawReadmeTable('h2'));
      table = (await codec.getNextFrame()).image;
    });
    final refresh = FakeRefresh();
    final key = GlobalKey();
    final dot = ValueNotifier((Offset.zero, 0.0));
    addTearDown(dot.dispose);
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: CustomPaint(
          foregroundPainter: _Finger(dot),
          child: MukihyllyApp(
            repository: fakeRepository(catalog: readmeCatalog()),
            collection: fakeCollection(
              settings: settings,
              entries: _mine()..removeWhere((id, _) => without.contains(id)),
            ),
            matcher: _Matcher(),
            capture: CaptureServices(
              photos: PhotoStore(docs),
              pipeline: FakePipeline(result: PhotoReady(seen, cutout: true)),
              camera: () => _TableCamera(table),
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
      ),
    );
    final phone = _Phone._(tester, out, key, dot);
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushReplacementNamed(route);
    await phone.settle();
    return phone;
  }

  /// Lets every picture decode and every movement end.
  Future<void> settle() async {
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await tester.pumpAndSettle();
    }
  }

  Future<void> toCamera() async {
    await tester.tap(find.text(Strings.addChoiceTitle).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-camera')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shutter')));
    await tester.pump();
  }

  Future<void> still(String name) =>
      _save(tester, _key, '$out/stills/$name.png');

  void record(String moment) =>
      _dir = Directory('$out/$moment')..createSync(recursive: true);

  /// One frame. A frame like the last one only makes the last one longer.
  Future<void> _frame() async {
    final now = (await tester.runAsync(() async {
      final data = await (await _imageOf(
        _key,
        _movingScale,
      )).toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    }))!;
    if (!listEquals(now, _last)) {
      _write();
      _last = now;
    }
    _lastMs += _shown;
  }

  void _write() {
    final last = _last;
    if (last == null) return;
    final number = (_n++).toString().padLeft(4, '0');
    File('${_dir!.path}/$number-$_lastMs.png').writeAsBytesSync(last);
    _lastMs = 0;
  }

  /// Plays [ms] of the app's own time.
  Future<void> play(int ms) async {
    for (var t = 0; t < ms; t += _step) {
      if (_fade > 0) _dot.value = (_dot.value.$1, --_fade / 8);
      // A picture that was asked for on this frame is there on the next.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: _step));
      await _frame();
    }
  }

  /// Shows the last frame for [ms] more.
  Future<void> hold(int ms) async {
    if (_last == null) await _frame();
    _lastMs += ms;
  }

  /// A finger comes down on [target], taps and goes.
  Future<void> tap(Finder target) async {
    final at = tester.getCenter(target);
    for (var i = 1; i <= 5; i++) {
      _dot.value = (at, i / 5);
      await tester.pump(const Duration(milliseconds: _step));
      await _frame();
    }
    await hold(120);
    await tester.tapAt(at);
    _fade = 8;
  }

  Future<void> end() async {
    _write();
    expect(tester.takeException(), isNull);
    // The clocks of the slips.
    await tester.pump(const Duration(seconds: 20));
    await tester.pumpAndSettle();
  }
}

/// The round mark of a finger on the glass.
class _Finger extends CustomPainter {
  _Finger(this.dot) : super(repaint: dot);

  final ValueNotifier<(Offset, double)> dot;

  @override
  void paint(Canvas canvas, Size size) {
    final (at, shown) = dot.value;
    if (shown == 0) return;
    final radius = 30 - 8 * shown;
    canvas
      ..drawCircle(
        at,
        radius,
        Paint()
          ..color = const Color(0xFF2E2A3A).withValues(alpha: 0.28 * shown),
      )
      ..drawCircle(
        at,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.9 * shown),
      );
  }

  @override
  bool shouldRepaint(_Finger old) => old.dot != dot;
}
