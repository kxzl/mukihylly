import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/preview/kit_gallery.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';

/// Phone size of the kit renders.
const Size kitPage = Size(412, 914);

/// Where the render test writes PNGs, if anywhere (`PENCIL_OUT=<folder>`).
final String? kitOut = Platform.environment['PENCIL_OUT'];

const rootKey = ValueKey('kit-root');

/// Pumps the gallery at phone size in [dark] or light, with the grain tile.
Future<void> pumpGallery(
  WidgetTester tester, {
  required bool dark,
  bool reduced = true,
  double dpr = 2,
}) async {
  tester.view.physicalSize = kitPage * dpr;
  tester.view.devicePixelRatio = dpr;
  addTearDown(tester.view.reset);
  await tester.runAsync(PencilGrain.ensure);
  // The same app as [KitGalleryApp], with the measured boundary inside the
  // route (the route transition has OpacityLayers of its own).
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: child!,
      ),
      home: const Scaffold(
        body: RepaintBoundary(key: rootKey, child: KitGallery()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The page as pixels at [ratio].
Future<ui.Image> shoot(WidgetTester tester, double ratio) async {
  final ro = tester.renderObject<RenderRepaintBoundary>(find.byKey(rootKey));
  return (await tester.runAsync(() => ro.toImage(pixelRatio: ratio)))!;
}

/// Writes [img] as [name] into [kitOut], when set.
Future<void> savePng(WidgetTester tester, ui.Image img, String name) async {
  final out = kitOut;
  if (out == null) return;
  await tester.runAsync(() async {
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(out).createSync(recursive: true);
    File('$out/$name').writeAsBytesSync(bd!.buffer.asUint8List());
  });
}
