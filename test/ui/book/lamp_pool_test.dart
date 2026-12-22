import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book_page.dart';
import 'package:mukihylly/ui/book/lamp_pool.dart';

import '../../helpers/fake_catalog.dart';

const _page = Size(400, 900);

/// The colour of the floor sheet at the pool's centre, at [scroll].
Future<int> _atCentre(
  WidgetTester tester, {
  required double scroll,
  required bool pool,
}) async {
  const above = 80.0;
  final recorder = ui.PictureRecorder();
  FloorSheetPainter(
    scroll: AlwaysStoppedAnimation(scroll),
    gap: 200,
    paper: AppColors.dark.paper,
    line: AppColors.dark.pencil,
    shadow: AppColors.transparent,
    pool: pool,
    above: above,
  ).paint(Canvas(recorder), Size(_page.width, _page.height - above));
  final image = recorder.endRecording().toImageSync(400, 820);
  final bytes = (await tester.runAsync(image.toByteData))!;
  final y = (_page.height * LampTokens.centreY - above).round();
  final o = (y * 400 + 200) * 4;
  return bytes.getUint32(o) >> 8;
}

int _rgb(Color c) => c.toARGB32() & 0xFFFFFF;

void main() {
  testWidgets('the pool stays where it is while the sheet scrolls', (
    tester,
  ) async {
    final lit = _rgb(LampTokens.steps.last);
    expect(await _atCentre(tester, scroll: 0, pool: true), lit);
    expect(await _atCentre(tester, scroll: 150, pool: true), lit);
    expect(
      await _atCentre(tester, scroll: 0, pool: false),
      _rgb(AppColors.dark.paper),
    );
  });

  test('the pool is cached and ends above the front lip', () {
    for (final size in const [Size(411, 914), Size(360, 640)]) {
      final paths = lampPoolPaths(size);
      expect(paths, hasLength(LampTokens.steps.length));
      expect(lampPoolPaths(size), same(paths));
      expect(
        paths.first.getBounds().bottom,
        lessThan(size.height - BookTokens.frontLip),
      );
    }
  });

  testWidgets('the evening colours the system bars', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: fakeCollection(),
      ),
    );
    await tester.pumpAndSettle();
    expect(SystemChrome.latestStyle, AppBars.evening);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(SystemChrome.latestStyle, AppBars.day);
  });
}
