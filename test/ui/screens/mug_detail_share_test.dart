import 'dart:io';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/routes.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_camera_gateway.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/fake_pipeline.dart';

const _mug = 'vd-1991-lantern';

/// What the page handed to the share sheet.
class _Sheet {
  final sent = <(Uint8List, bool)>[];
  bool fail = false;

  Future<void> share(
    Uint8List photo, {
    required bool cutout,
    Rect? origin,
  }) async {
    sent.add((photo, cutout));
    expect(origin, isNot(Rect.zero));
    if (fail) throw const FileSystemException('No space left on device');
  }
}

Future<_Sheet> _pump(
  WidgetTester tester, {
  Mark mark = Mark.owned,
  bool photo = true,
  bool file = true,
  bool cutout = false,
  String language = 'en',
  UiSize size = UiSize.normal,
  double phoneText = 1,
}) async {
  tester.view
    ..physicalSize = const Size(360, 740)
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = phoneText;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  addTearDown(() => L10n.setLanguage('en'));
  final docs = Directory.systemTemp.createTempSync('share-page');
  addTearDown(() => docs.deleteSync(recursive: true));
  if (file) {
    File('${docs.path}/photos/$_mug.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(tinyPng());
  }
  final store = fakeCollection(
    settings: AppSettings(language: language, uiSize: size),
    entries: {
      _mug: CollectionEntry(
        mark: mark,
        added: DateTime(2026, 12, 1),
        photo: photo ? 'photos/$_mug.png' : null,
        extra: {if (cutout) 'photoCutout': true},
      ),
    },
  );
  addTearDown(store.dispose);
  final sheet = _Sheet();
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: store,
      capture: CaptureServices(
        photos: PhotoStore(docs),
        pipeline: FakePipeline(),
        camera: FakeCameraGateway.new,
        sharePicture: sheet.share,
      ),
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushReplacementNamed(AppRoutes.mug(_mug));
  await tester.pumpAndSettle();
  return sheet;
}

final _share = find.byKey(const ValueKey('photo-share'));
final _take = find.byKey(const ValueKey('photo-add'));
final _failed = find.byKey(const ValueKey('share-failed'));

Future<void> _tap(WidgetTester tester) async {
  await tester.ensureVisible(_share);
  await tester.pumpAndSettle();
  await tester.tap(_share);
  // The photo file is really read, one step of it in each turn.
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('shares the own photo; a closed sheet says nothing', (
    tester,
  ) async {
    final sheet = await _pump(tester, cutout: true);
    await _tap(tester);
    expect(sheet.sent.single.$1, tinyPng());
    expect(sheet.sent.single.$2, isTrue);
    expect(_failed, findsNothing);
    await _tap(tester);
    expect(sheet.sent, hasLength(2));
  });

  testWidgets('no own photo, no button: the catalog picture is not ours', (
    tester,
  ) async {
    await _pump(tester, photo: false);
    expect(_take, findsOneWidget);
    expect(_share, findsNothing);
  });

  testWidgets('a wishlist mug with a kept photo has no button', (tester) async {
    await _pump(tester, mark: Mark.wishlist);
    expect(_share, findsNothing);
  });

  testWidgets('a failure says so, and the next try clears it', (tester) async {
    final sheet = await _pump(tester);
    sheet.fail = true;
    await _tap(tester);
    expect(find.text(Strings.photoShareFailed), findsOneWidget);
    sheet.fail = false;
    await _tap(tester);
    expect(_failed, findsNothing);
  });

  testWidgets('a photo file that is gone says so', (tester) async {
    final sheet = await _pump(tester, file: false);
    await _tap(tester);
    expect(sheet.sent, isEmpty);
    expect(_failed, findsOneWidget);
  });

  testWidgets('a screen reader hears a button with its words', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);
    expect(
      tester.getSemantics(_share),
      isSemantics(
        label: 'Share my picture',
        isButton: true,
        hasTapAction: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('normal text: beside "Retake my photo"', (tester) async {
    await _pump(tester);
    expect(
      tester.getTopLeft(_share).dx,
      greaterThan(tester.getTopRight(_take).dx),
    );
    expect(tester.getBottomLeft(_share).dy, lessThan(740));
  });

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    for (final (size, phoneText) in [
      (UiSize.normal, 1.0),
      (UiSize.extraLarge, 1.0),
      (UiSize.extraLarge, 2.0),
    ]) {
      testWidgets(
        '$language at 360 dp, ${size.name} x$phoneText: whole words',
        (tester) async {
          final sheet = await _pump(
            tester,
            language: language,
            size: size,
            phoneText: phoneText,
          );
          sheet.fail = true;
          await _tap(tester);
          for (final text in [
            Strings.photoReplace,
            Strings.photoShare,
            Strings.photoShareFailed,
          ]) {
            final paragraph = tester.renderObject<RenderParagraph>(
              find.descendant(
                of: find.text(text),
                matching: find.byType(RichText),
              ),
            );
            expect(paragraph.didExceedMaxLines, isFalse, reason: text);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
