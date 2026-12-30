import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/camera_gateway.dart';
import 'package:mukihylly/data/frame_analyzer.dart';
import 'package:mukihylly/data/phone_settings.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/screens/find_screen.dart';
import 'package:mukihylly/ui/screens/scan_screen.dart';
import 'package:mukihylly/ui/ui_scale.dart';
import 'package:mukihylly/ui/widgets/camera_parts.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_camera_gateway.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/fake_pipeline.dart';
import '../../helpers/fixture_catalog.dart';
import '../../helpers/wait_for.dart';
import 'scan_live_test.dart' as live;
import 'scan_screen_test.dart' as base;

const Size _phone = Size(360, 740);

Finder _key(String key) => find.byKey(ValueKey(key));

/// The scan screen on a small phone with "Extra large" (or [size]) and the
/// phone's own font at [font].
Future<FakeCameraGateway> _open(
  WidgetTester tester, {
  UiSize size = UiSize.extraLarge,
  double font = 1,
  FakeCameraGateway? camera,
  String language = 'en',
  String? name,
  String renamed = 'alpha',
  Size phone = _phone,
  Set<String> owned = const {},
}) async {
  tester.view
    ..physicalSize = phone * 2
    ..devicePixelRatio = 2
    ..padding = const FakeViewPadding(top: 48, bottom: 96)
    ..viewPadding = const FakeViewPadding(top: 48, bottom: 96);
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = font;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final world = base.World(null);
  addTearDown(world.dispose);
  final gateway = camera ?? FakeCameraGateway();
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: _catalog(name, renamed)),
      collection: fakeCollection(
        entries: {for (final id in owned) id: base.owned()},
        settings: AppSettings(uiSize: size, language: language),
      ),
      capture: CaptureServices(
        photos: PhotoStore(world.docs),
        pipeline: FakePipeline(result: PhotoReady(tinyPng(), cutout: true)),
        camera: () => gateway,
        pickPhoto: () async => null,
        frameAnalyzer: (_) => _analyzer,
      ),
      matcher: base.ScriptedMatcher([base.sure('alpha')]),
    ),
  );
  await tester.pumpAndSettle();
  ScanScreen.open(tester.element(find.byType(Scaffold).first));
  await tester.pumpAndSettle();
  return gateway;
}

/// The fixture catalog, the mug [id] renamed to [name] when given.
Catalog _catalog(String? name, String id) {
  final catalog = fixtureCatalog();
  if (name == null) return catalog;
  final json = catalog.toJson();
  final mug = (json['mugs'] as List).cast<Map<String, dynamic>>().firstWhere(
    (m) => m['id'] == id,
  );
  mug['name'] = name;
  mug.removeWhere((key, _) => key.startsWith('name_'));
  return Catalog.fromJson(json);
}

late live.ScriptedAnalyzer _analyzer;

void _script(FutureOr<FrameOutcome> Function() answer) =>
    _analyzer = live.ScriptedAnalyzer([answer]);

Future<void> _feed(
  WidgetTester tester,
  FakeCameraGateway camera,
  int ms,
) async {
  for (var at = 400; at <= ms; at += 400) {
    camera.emit(live.frame(at));
    await tester.pump();
    await tester.pump();
  }
  await tester.pump(const Duration(milliseconds: 50));
}

/// The whole of [finder] is on the screen and a tap in its middle reaches it.
void _expectReachable(WidgetTester tester, Finder finder) {
  final rect = tester.getRect(finder);
  final screen =
      Offset.zero & (tester.view.physicalSize / tester.view.devicePixelRatio);
  expect(
    screen.expandToInclude(rect),
    screen,
    reason: '$finder is off the screen: $rect',
  );
  expect(finder.hitTestable(), findsOneWidget, reason: '$finder is covered');
}

/// No word of [finder] is cut off.
void _expectWhole(WidgetTester tester, Finder finder) {
  for (final element
      in find
          .descendant(of: finder, matching: find.byType(RichText))
          .evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason: '"${paragraph.text.toPlainText()}" is cut',
    );
  }
}

void _expectClearOfBar(WidgetTester tester, Finder finder) {
  for (final button in [base.done, find.byTooltip(Strings.captureClose)]) {
    expect(
      tester.getRect(button).overlaps(tester.getRect(finder)),
      isFalse,
      reason: 'the top bar covers $finder',
    );
  }
}

/// Frames from [from] to [from] + [ms], so a second look comes after the first.
Future<void> _feedFrom(
  WidgetTester tester,
  FakeCameraGateway camera,
  int from,
  int ms,
) async {
  for (var at = from + 400; at <= from + ms; at += 400) {
    camera.emit(live.frame(at));
    await tester.pump();
    await tester.pump();
  }
  await tester.pump(const Duration(milliseconds: 50));
}

/// Adds Alpha from the strip, so the Undo chip is up, then shows a second mug:
/// its strip is on screen, under the chip.
Future<FakeCameraGateway> _secondStrip(
  WidgetTester tester, {
  required UiSize size,
  required double font,
  String language = 'en',
  String? name,
  Size phone = _phone,
  Set<String> owned = const {},
}) async {
  var id = 'alpha';
  _script(() => live.matched(live.strict(id)));
  final camera = await _open(
    tester,
    size: size,
    font: font,
    language: language,
    name: name,
    renamed: 'gamma',
    phone: phone,
    owned: owned,
  );
  await _feed(tester, camera, 2000);
  await _pickTile(tester, 'alpha');
  id = 'gamma';
  await _feedFrom(tester, camera, 6000, 6000);
  // One more frame, so the glyph warm-up is not the one on the screen.
  await tester.pump(const Duration(milliseconds: 50));
  expect(_key('scan-strip-gamma'), findsOneWidget);
  return camera;
}

/// Taps [id] in the strip and waits for the Undo chip.
Future<void> _pickTile(WidgetTester tester, String id) async {
  await tester.ensureVisible(_key('scan-strip-$id'));
  await tester.pumpAndSettle();
  await tester.tap(_key('scan-strip-$id'));
  await tester.pump();
  await pumpUntil(
    tester,
    () => _key('scan-undo-chip').evaluate().isNotEmpty,
    reason: 'the Undo chip',
  );
}

/// Opens "More" from the strip.
Future<void> _openMore(WidgetTester tester) async {
  await tester.ensureVisible(_key('scan-more'));
  await tester.pumpAndSettle();
  await tester.tap(_key('scan-more'));
  await tester.pumpAndSettle();
}

/// The whole of [finder] shows in the scrolling part it is in, or on the
/// screen, without scrolling.
void _expectShows(WidgetTester tester, Finder finder) {
  final scroll = find.ancestor(
    of: finder,
    matching: find.byType(SingleChildScrollView),
  );
  final rect = tester.getRect(finder);
  final view = tester.getRect(scroll);
  expect(
    view.expandToInclude(rect),
    view,
    reason: '$finder needs scrolling: $rect in $view',
  );
}

/// The whole of [finder], picture and full name, can be brought into view:
/// at once, or its top and its bottom by scrolling.
Future<void> _expectAllReachable(WidgetTester tester, Finder finder) async {
  _expectWhole(tester, finder);
  Rect view() => tester.getRect(
    find.ancestor(of: finder, matching: find.byType(SingleChildScrollView)),
  );
  final element = tester.element(finder);
  for (final end in [0.0, 1.0]) {
    await Scrollable.ensureVisible(element, alignment: end);
    await tester.pumpAndSettle();
    final rect = tester.getRect(finder);
    final at = end == 0 ? rect.top : rect.bottom;
    expect(
      at,
      inInclusiveRange(view().top - 0.5, view().bottom + 0.5),
      reason: '$finder cannot be scrolled to its ${end == 0 ? 'top' : 'end'}',
    );
  }
}

/// Every text on the screen is whole: not cut, and no word broken in two.
void _expectReads(WidgetTester tester) {
  for (final element in find.byType(RichText).evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    final text = paragraph.text.toPlainText();
    expect(paragraph.didExceedMaxLines, isFalse, reason: '"$text" is cut');
    for (final word in RegExp(r'[^ \n]+').allMatches(text)) {
      final lines = paragraph
          .getBoxesForSelection(
            TextSelection(baseOffset: word.start, extentOffset: word.end),
          )
          .map((box) => box.top.round())
          .toSet();
      expect(
        lines.length,
        lessThanOrEqualTo(1),
        reason: '"${word[0]}" breaks in "$text"',
      );
    }
  }
}

/// How big [finder]'s words are drawn, in the phone's own pixels.
double _drawnSize(WidgetTester tester, Finder finder) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.descendant(of: finder, matching: find.byType(RichText)).last,
  );
  final zoom = paragraph.getTransformTo(null).getMaxScaleOnAxis();
  return paragraph.textScaler.scale(paragraph.text.style!.fontSize!) * zoom;
}

/// Whether the scan screen is at its tightest: see `_isCompact`.
bool _veryLarge(UiSize size, double font, double width) {
  final text = size.factor * UiScale.clampPhoneText(font, size.factor);
  return text >= 1.45 || text >= 1.3 && width / size.factor < 260;
}

/// Scrolls to [finder] if it waits under the fold, then taps would reach it.
Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  _expectReachable(tester, finder);
}

/// The count is as big as small text is at the chosen size: not shrunk.
void _expectCountReads(WidgetTester tester, UiSize size, double font) {
  final phoneText = UiScale.clampPhoneText(font, size.factor);
  expect(
    _drawnSize(tester, _key('scan-count')),
    greaterThanOrEqualTo(AppTextSizes.word * size.factor * phoneText - 0.1),
    reason: 'the count is too small',
  );
}

void main() {
  setUpAll(loadBundledFonts);

  for (final size in UiSize.values) {
    for (final font in [1.0, 2.0]) {
      for (final width in [320.0, 360.0, 411.0]) {
        for (final language in ['en', 'nb', 'fi', 'sv']) {
          testWidgets('${width.toInt()}, ${size.name}, font $font, $language: '
              'the likely mugs and the list read whole, an owned one too', (
            tester,
          ) async {
            addTearDown(() => L10n.setLanguage('en'));
            await _secondStrip(
              tester,
              size: size,
              font: font,
              language: language,
              phone: Size(width, _phone.height),
              owned: {'gamma'},
            );
            expect(
              find.descendant(
                of: _key('scan-strip-gamma'),
                matching: find.text(Strings.youHaveIt),
              ),
              findsOneWidget,
            );
            _expectReads(tester);
            // With very large text the count gives its line to the likely
            // mugs.
            if (_veryLarge(size, font, width)) {
              expect(_key('scan-count'), findsNothing);
            } else {
              _expectCountReads(tester, size, font);
            }
            await _openMore(tester);
            await _scrollTo(tester, _key('scan-own'));
            _expectWhole(tester, _key('scan-own'));
            expect(tester.takeException(), isNull);
            await tester.pump(const Duration(seconds: 30));
          });
        }
      }
    }
  }

  const harbour = 'A Long Winter Evening by the Frozen Harbour Lighthouse';
  for (final size in UiSize.values) {
    for (final font in [1.0, 1.3, 1.6, 2.0]) {
      for (final width in [320.0, 360.0, 411.0]) {
        for (final language in ['en', 'nb', 'fi', 'sv']) {
          for (final name in [null, harbour]) {
            testWidgets('second mug ${width.toInt()}, ${size.name}, font '
                '$font, $language, ${name == null ? 'short' : 'long'} name: '
                'the first likely mug shows at once', (tester) async {
              addTearDown(() => L10n.setLanguage('en'));
              await _secondStrip(
                tester,
                size: size,
                font: font,
                language: language,
                name: name,
                phone: Size(width, _phone.height),
              );
              final first = _key('scan-strip-gamma');
              expect(base.undo.hitTestable(), findsOneWidget);
              _expectReads(tester);
              if (name == null) {
                _expectShows(tester, first);
              } else {
                await _expectAllReachable(tester, first);
              }
              expect(tester.takeException(), isNull);
              await tester.pump(const Duration(seconds: 30));
            });
          }
        }
      }
    }
  }

  const long = 'A Long Winter Evening by the Frozen Harbour Lighthouse';
  for (final size in UiSize.values) {
    for (final width in [320.0, 360.0, 411.0]) {
      for (final language in ['en', 'nb', 'fi', 'sv']) {
        testWidgets('${width.toInt()}, ${size.name}, $language: a long name '
            'is whole in the added note', (tester) async {
          addTearDown(() => L10n.setLanguage('en'));
          _script(live.always(live.matched(live.strict('alpha'))));
          final camera = await _open(
            tester,
            size: size,
            language: language,
            name: long,
            phone: Size(width, _phone.height),
          );
          await _feed(tester, camera, 2000);
          await _pickTile(tester, 'alpha');
          _expectReads(tester);
          _expectCountReads(tester, size, 1);
          expect(base.undo.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pump(const Duration(seconds: 30));
        });
      }
    }
  }

  for (final (size, font) in [
    (UiSize.extraLarge, 1.0),
    (UiSize.normal, 2.0),
    (UiSize.large, 2.0),
    (UiSize.extraLarge, 2.0),
  ]) {
    for (final language in ['en', 'nb', 'fi', 'sv']) {
      testWidgets('320, ${size.name}, font $font, $language: Close and Done '
          'are whole', (tester) async {
        addTearDown(() => L10n.setLanguage('en'));
        const phone = Size(320, 740);
        // With nothing added and with the count between them.
        _script(live.always(live.matched(live.strict('alpha'))));
        final camera = await _open(
          tester,
          size: size,
          font: font,
          language: language,
          phone: phone,
        );
        final close = find.byTooltip(Strings.captureClose);
        void whole() {
          for (final button in [close, base.done]) {
            final rect = tester.getRect(button);
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(phone.width));
            expect(rect.height, greaterThanOrEqualTo(48));
            _expectWhole(tester, button);
          }
          expect(
            tester.getRect(close).overlaps(tester.getRect(base.done)),
            isFalse,
          );
          expect(tester.takeException(), isNull);
        }

        whole();
        expect(close.hitTestable(), findsOneWidget);
        expect(base.done.hitTestable(), findsOneWidget);
        await _feed(tester, camera, 2000);
        await _pickTile(tester, 'alpha');
        whole();
        expect(_key('scan-count').hitTestable(), findsOneWidget);
        expect(close.hitTestable(), findsOneWidget);
        expect(base.done.hitTestable(), findsOneWidget);
        await tester.pump(const Duration(seconds: 30));
      });
    }
  }

  for (final (size, font) in [
    for (final size in UiSize.values)
      for (final font in [1.0, 2.0]) (size, font),
  ]) {
    for (final width in [320.0, 360.0]) {
      for (final language in ['en', 'fi']) {
        testWidgets('second mug, ${size.name}, font $font, ${width.toInt()}, '
            '$language: the Undo chip covers none of the likely mugs', (
          tester,
        ) async {
          addTearDown(() => L10n.setLanguage('en'));
          await _secondStrip(
            tester,
            size: size,
            font: font,
            language: language,
            phone: Size(width, _phone.height),
          );
          final chip = _key('scan-undo-chip');
          expect(chip, findsOneWidget);
          // One scroll holds the chip and the likely mugs, so neither lies on
          // the other.
          final list = find.ancestor(
            of: _key('scan-strip'),
            matching: find.byType(SingleChildScrollView),
          );
          expect(find.descendant(of: list, matching: chip), findsOneWidget);
          expect(
            tester.getRect(chip).overlaps(tester.getRect(_key('scan-strip'))),
            isFalse,
          );
          expect(tester.getSize(list).height, greaterThanOrEqualTo(80));
          expect(base.shutter.hitTestable(), findsOneWidget);
          await _scrollTo(tester, base.gallery);
          for (final key in ['scan-strip-gamma', 'scan-search']) {
            await tester.ensureVisible(_key(key));
            await tester.pumpAndSettle();
            expect(_key(key).hitTestable(), findsOneWidget);
          }
          await tester.ensureVisible(base.undo);
          await tester.pumpAndSettle();
          expect(base.undo.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pump(const Duration(seconds: 30));
        });
      }
    }
  }

  for (final list in ['scan-more', 'scan-search']) {
    testWidgets('the Undo chip is away while $list is open, and comes back', (
      tester,
    ) async {
      await _secondStrip(tester, size: UiSize.extraLarge, font: 1);
      await tester.ensureVisible(_key(list));
      await tester.pumpAndSettle();
      await tester.tap(_key(list));
      await tester.pumpAndSettle();
      expect(_key('scan-undo-chip'), findsNothing);
      await tester.pump(const Duration(seconds: 30));
      final back = _key(list == 'scan-more' ? 'scan-none' : 'scan-search-back');
      await tester.ensureVisible(back);
      await tester.pumpAndSettle();
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(base.undo.hitTestable(), findsOneWidget);
      await tester.pump(const Duration(seconds: 30));
    });
  }

  for (final (name, size, font) in [
    ('Normal', UiSize.normal, 1.0),
    ('Normal, font 2.0', UiSize.normal, 2.0),
    ('Extra large', UiSize.extraLarge, 1.0),
    ('Extra large, font 2.0', UiSize.extraLarge, 2.0),
  ]) {
    for (final pictures in [true, false]) {
      testWidgets('$name: the sure strip and its list fit (catalog pictures: '
          '$pictures)', (tester) async {
        AppConfig.debugCatalogPictures = pictures;
        addTearDown(() => AppConfig.debugCatalogPictures = null);
        _script(live.always(live.matched(live.strict('alpha'))));
        final camera = await _open(tester, size: size, font: font);
        await _feed(tester, camera, 2000);
        _expectShows(tester, _key('scan-strip-alpha'));
        _expectClearOfBar(tester, _key('scan-strip-alpha'));
        _expectReachable(tester, base.shutter);
        _expectReachable(tester, base.gallery);
        for (final key in ['scan-more', 'scan-again', 'scan-search']) {
          await _scrollTo(tester, _key(key));
          _expectWhole(tester, _key(key));
        }
        await _openMore(tester);
        await _scrollTo(tester, _key('scan-own'));
        _expectWhole(tester, _key('scan-own'));
        await _scrollTo(tester, _key('scan-choice-alpha'));
        _expectReachable(tester, _key('scan-none'));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('$name: the likely mugs and the search fit', (tester) async {
      _script(live.always(live.matched(base.unsure(['alpha', 'beta']))));
      final camera = await _open(tester, size: size, font: font);
      await _feed(tester, camera, 3200);
      expect(_key('scan-strip'), findsOneWidget);
      _expectReachable(tester, base.shutter);
      _expectReachable(tester, base.gallery);
      expect(tester.getSize(base.shutter).width, greaterThanOrEqualTo(64));
      await tester.ensureVisible(_key('scan-search'));
      await tester.pumpAndSettle();
      await tester.tap(_key('scan-search'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 600);
      await tester.pumpAndSettle();
      final title = find.text(Strings.scanSearchTitle);
      if (title.evaluate().isNotEmpty) _expectClearOfBar(tester, title);
      _expectClearOfBar(tester, _key('scan-search-field'));
      _expectReachable(tester, _key('scan-search-back'));
    });

    testWidgets('$name: Close and Take photo have their words, clear of the '
        'rest', (tester) async {
      _script(live.always(live.matched(live.strict('alpha'))));
      await _open(tester, size: size, font: font);
      final close = find.byTooltip(Strings.captureClose);
      final word = find.text(Strings.captureShutter);
      expect(
        find.descendant(of: close, matching: find.text(Strings.captureClose)),
        findsOneWidget,
      );
      expect(find.descendant(of: base.shutter, matching: word), findsOneWidget);
      final others = [
        close,
        base.done,
        base.gallery,
        if (_key('scan-hint').evaluate().isNotEmpty) _key('scan-hint'),
      ];
      for (final other in others) {
        expect(
          tester.getRect(base.shutter).overlaps(tester.getRect(other)),
          isFalse,
          reason: 'the shutter and $other',
        );
      }
      expect(
        tester.getRect(close).overlaps(tester.getRect(base.done)),
        isFalse,
      );
      _expectReachable(tester, word);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$name: the camera switched off has ways on', (tester) async {
      _script(live.always(live.matched(live.run('alpha'))));
      await _open(
        tester,
        size: size,
        font: font,
        camera: FakeCameraGateway()
          ..openFailure = const CameraGatewayException(
            CameraFailure.permissionDenied,
            'no',
          ),
      );
      for (final key in ['camera-settings', 'scan-find', 'scan-gallery']) {
        _expectReachable(tester, _key(key));
      }
      // One Close, the top bar's.
      expect(_key('capture-close'), findsNothing);
      _expectReachable(tester, find.byType(CameraCloseButton));
    });
  }

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    testWidgets('Extra large, $language: a long name is whole in the strip', (
      tester,
    ) async {
      addTearDown(() => L10n.setLanguage('en'));
      const long =
          'Sunny Midsummer Preparations on the Frozen Lighthouse Shore';
      _script(live.always(live.matched(live.strict('alpha'))));
      final camera = await _open(tester, language: language, name: long);
      await _feed(tester, camera, 2000);
      _expectWhole(tester, _key('scan-strip-alpha'));
      await _scrollTo(tester, _key('scan-strip-alpha'));
      expect(tester.takeException(), isNull);
    });
  }

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    testWidgets(
      'Normal, $language: Gallery stays one word beside "Take photo"',
      (tester) async {
        addTearDown(() => L10n.setLanguage('en'));
        _script(live.always(live.matched(live.strict('alpha'))));
        await _open(tester, size: UiSize.normal, language: language);
        final words = find.descendant(
          of: base.gallery,
          matching: find.byType(RichText),
        );
        final paragraph = tester.renderObject<RenderParagraph>(words);
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(
            baseOffset: 0,
            extentOffset: paragraph.text.toPlainText().length,
          ),
        );
        expect(boxes.map((box) => box.top).toSet(), hasLength(1));
      },
    );
  }

  testWidgets('large text: Undo and the whole name after an add', (
    tester,
  ) async {
    _script(live.always(live.matched(live.strict('alpha'))));
    final camera = await _open(tester, font: 2);
    await _feed(tester, camera, 2000);
    await _pickTile(tester, 'alpha');
    _expectReachable(tester, base.undo);
    _expectWhole(tester, _key('scan-undo-chip'));
    _expectClearOfBar(tester, _key('scan-undo-chip'));
    _expectWhole(tester, _key('scan-count'));
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('the small text under the pictures is 16', (tester) async {
    _script(live.always(live.matched(live.strict('alpha'))));
    final camera = await _open(tester, size: UiSize.normal, owned: {'alpha'});
    await _feed(tester, camera, 2000);
    for (final text in ['Alpha Mug', Strings.youHaveIt]) {
      final words = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.descendant(
            of: _key('scan-strip-alpha'),
            matching: find.text(text),
          ),
          matching: find.byType(RichText),
        ),
      );
      expect(
        words.text.style!.fontSize,
        greaterThanOrEqualTo(AppTextSizes.word),
      );
    }
  });

  testWidgets('camera off: "Find by name" opens Find a mug', (tester) async {
    _script(live.always(live.matched(live.run('alpha'))));
    await _open(
      tester,
      camera: FakeCameraGateway()
        ..openFailure = const CameraGatewayException(
          CameraFailure.permissionDenied,
          'no',
        ),
    );
    await tester.tap(_key('scan-find'));
    await tester.pumpAndSettle();
    expect(find.byType(FindScreen), findsOneWidget);
    expect(find.byType(ScanScreen), findsNothing);
  });

  testWidgets('the settings button asks the phone, and goes if it cannot', (
    tester,
  ) async {
    final calls = <String>[];
    var works = true;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(phoneSettingsChannel, (call) async {
      calls.add(call.method);
      if (!works) throw MissingPluginException();
      return true;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(phoneSettingsChannel, null),
    );
    _script(live.always(live.matched(live.run('alpha'))));
    await _open(
      tester,
      camera: FakeCameraGateway()
        ..openFailure = const CameraGatewayException(
          CameraFailure.permissionDenied,
          'no',
        ),
    );
    await tester.tap(_key('camera-settings'));
    await tester.pumpAndSettle();
    expect(calls, ['openAppSettings']);
    expect(_key('camera-settings'), findsOneWidget);
    works = false;
    await tester.tap(_key('camera-settings'));
    await tester.pumpAndSettle();
    expect(_key('camera-settings'), findsNothing);
  });
}
