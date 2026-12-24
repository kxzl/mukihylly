import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/routes.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/wide_app.dart';

/// Pictures of every page on folding phones and tablets, with invented mugs.
/// Only runs when `WIDE_SHOTS` names a folder:
///
///     WIDE_SHOTS=/some/folder flutter test test/ui/wide_shots_test.dart
///
/// `WIDE_SIZES=673x841,800x1280`, `WIDE_PAGES=shelf60,mug`, `WIDE_LARGE=1`
/// (Extra large), `WIDE_DARK=1` and `WIDE_SCENE=<scene id>` narrow or change the
/// set; `WIDE_RATIO=2` draws finer pictures.
const _sizes =
    '344x882,360x880,412x915,420x841,673x841,841x673,768x884,884x768,600x960,'
    '960x600,800x1280,1280x800';

void main() {
  final env = Platform.environment;
  final out = env['WIDE_SHOTS'];
  final large = env['WIDE_LARGE'] == '1';
  final dark = env['WIDE_DARK'] == '1';
  final ratio = double.parse(env['WIDE_RATIO'] ?? '1');
  final only = env['WIDE_PAGES']?.split(',');
  setUpAll(loadBundledFonts);

  final sizes = [
    for (final s in (env['WIDE_SIZES'] ?? _sizes).split(','))
      Size(double.parse(s.split('x')[0]), double.parse(s.split('x')[1])),
  ];

  void shot(
    String name,
    String route, {
    int owned = 20,
    bool camera = true,
    bool still = true,
    Future<void> Function(WidgetTester tester)? after,
  }) {
    if (only != null && !only.contains(name)) return;
    for (final size in sizes) {
      final file =
          '$name-${size.width.round()}x${size.height.round()}'
          '${large ? '-xl' : ''}${dark ? '-dark' : ''}';
      testWidgets(file, skip: out == null, (tester) async {
        tester.view
          ..physicalSize = size * 2
          ..devicePixelRatio = 2
          ..padding = const FakeViewPadding(top: 60, bottom: 40)
          ..viewPadding = const FakeViewPadding(top: 60, bottom: 40);
        addTearDown(tester.view.reset);
        final key = GlobalKey();
        final app = await wideApp(
          tester,
          owned: owned,
          size: large ? UiSize.values.last : UiSize.normal,
          theme: dark ? ThemeSetting.dark : ThemeSetting.light,
          pictures: true,
          answers: camera,
          scenery: env['WIDE_SCENE'] ?? 'pencil-harbour-morning',
          key: key,
        );
        await tester.pumpWidget(app);
        Future<void> settle() async {
          for (var i = 0; i < 4; i++) {
            await tester.pump(const Duration(milliseconds: 600));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 120)),
            );
          }
          await tester.pump(const Duration(milliseconds: 600));
        }

        await settle();
        tester
            .state<NavigatorState>(find.byType(Navigator).first)
            .pushReplacementNamed(route);
        await settle();
        if (after != null) {
          await after(tester);
          if (still) await settle();
        }
        final problem = tester.takeException();
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: ratio);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$out/$file.png')
            ..parent.createSync(recursive: true)
            ..writeAsBytesSync(data!.buffer.asUint8List());
        });
        expect(problem, isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 20));
      });
    }
  }

  Future<void> wait(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> openCamera(WidgetTester tester) async {
    await tester.tap(find.text(Strings.addChoiceTitle).first);
    await wait(tester);
    await tester.tap(find.byKey(const ValueKey('add-camera')));
  }

  shot('shelf0', AppRoutes.shelf, owned: 0);
  shot('shelf3', AppRoutes.shelf, owned: 3);
  shot('shelf60', AppRoutes.shelf, owned: 60);
  shot('mug', AppRoutes.mug('m0'));
  shot(
    'mug-down',
    AppRoutes.mug('m0'),
    after: (tester) async {
      await tester.drag(
        find.byType(CustomScrollView).last,
        const Offset(0, -2000),
      );
    },
  );
  shot('series', AppRoutes.series(wideSeries.first));
  shot('missing', AppRoutes.missing);
  shot('find', AppRoutes.find);
  shot(
    'find-typed',
    AppRoutes.find,
    after: (tester) async {
      await tester.enterText(find.byType(EditableText), 'qu');
      FocusManager.instance.primaryFocus?.unfocus();
    },
  );
  shot('overview', AppRoutes.overview);
  shot('settings', AppRoutes.settings);
  shot('look', AppRoutes.look);
  shot('safe', AppRoutes.safe);
  shot('scenery', AppRoutes.scenery);
  shot('about', AppRoutes.about);
  shot(
    'add',
    AppRoutes.shelf,
    after: (tester) => tester.tap(find.text(Strings.addChoiceTitle).first),
  );
  shot(
    'question',
    AppRoutes.mug('m0'),
    after: (tester) async {
      final button = find.byKey(const ValueKey('remove-from-shelf'));
      await tester.scrollUntilVisible(
        button,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(button);
      await wait(tester);
      await tester.tap(button);
    },
  );
  shot('camera-wait', AppRoutes.shelf, camera: false, after: openCamera);
  shot('camera', AppRoutes.shelf, after: openCamera);
  shot(
    'camera-ask',
    AppRoutes.shelf,
    after: (tester) async {
      await openCamera(tester);
      await wait(tester);
      await tester.tap(find.byKey(const ValueKey('shutter')));
    },
  );
  shot(
    'turn',
    AppRoutes.shelf,
    still: false,
    after: (tester) async {
      await tester.tap(find.byKey(ValueKey('tab-icon-${Strings.navOverview}')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));
    },
  );
}
