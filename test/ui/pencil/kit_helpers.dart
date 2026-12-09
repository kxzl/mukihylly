import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/preview/popup_kit_gallery.dart';
import 'package:mukihylly/preview/kit_gallery.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/pencil/pencil_painters.dart';

/// Phone size of the kit renders.
const Size kitPage = Size(412, 914);

/// Where the render test writes PNGs, if anywhere (`PENCIL_OUT=<folder>`).
final String? kitOut = Platform.environment['PENCIL_OUT'];

const rootKey = ValueKey('kit-root');

/// Pumps gallery [page] (1 or 2) at phone size in [dark] or light, with the
/// grain tile.
Future<void> pumpGallery(
  WidgetTester tester, {
  required bool dark,
  bool reduced = true,
  double dpr = 2,
  int page = 1,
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
      home: Scaffold(
        body: RepaintBoundary(
          key: rootKey,
          child: page == 2 ? const KitGallery2() : const KitGallery(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Pumps page 1 or 2 of the pop-up kit gallery at phone size in [dark] or
/// light, with the grain tile, the same way as [pumpGallery].
Future<void> pumpPopupGallery(
  WidgetTester tester, {
  required bool dark,
  int page = 1,
  bool reduced = true,
}) async {
  tester.view.physicalSize = kitPage * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.runAsync(PencilGrain.ensure);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: child!,
      ),
      home: Scaffold(
        body: RepaintBoundary(
          key: rootKey,
          child: page == 2 ? const PopupKitGallery2() : const PopupKitGallery(),
        ),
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

/// Every kit painter in [style]: per kind, a base and one variant per
/// constructor field, each with only that field changed. The guard test
/// draws them all; the cache test expects each variant to be a new picture.
Map<String, (PencilPainter, List<(String, PencilPainter)>)> painterVariants(
  PencilStyle style,
) {
  final c = style.colors;
  return {
    'paper': (PaperPainter(style), [('wash', PaperPainter(style, wash: 0.7))]),
    'card': (
      CardPainter(style),
      [
        ('tint', CardPainter(style, tint: c.noteFill(PencilTint.lamp))),
        ('seed', CardPainter(style, seed: 2)),
        ('radius', CardPainter(style, radius: 20)),
        ('rim', CardPainter(style, rim: 0.8)),
        ('focused', CardPainter(style, focused: true)),
      ],
    ),
    'pill': (
      PillPainter(style),
      [
        ('accent', PillPainter(style, accent: c.primary)),
        ('wash', PillPainter(style, wash: 0.3)),
        ('band', PillPainter(style, band: 4)),
        ('seed', PillPainter(style, seed: 2)),
        ('focused', PillPainter(style, focused: true)),
        ('printed', PillPainter(style, printed: true)),
        ('standing', PillPainter(style, standing: true)),
        ('pullTab', PillPainter(style, pullTab: true)),
        ('pullTab+printed', PillPainter(style, pullTab: true, printed: true)),
        (
          'pullTab+standing+accent',
          PillPainter(
            style,
            pullTab: true,
            standing: true,
            accent: c.primary,
            wash: 0.4,
          ),
        ),
        (
          'accent+wash+focused',
          PillPainter(style, accent: c.lavender, wash: 0.4, focused: true),
        ),
      ],
    ),
    'disc': (
      DiscPainter(style),
      [
        ('star', DiscPainter(style, star: true)),
        ('seed', DiscPainter(style, seed: 4)),
        ('focused', DiscPainter(style, focused: true)),
      ],
    ),
    'plank': (PlankPainter(style), [('seed', PlankPainter(style, seed: 6))]),
    'step': (StepPainter(style), [('seed', StepPainter(style, seed: 6))]),
    'tag': (
      TagPainter(style),
      [
        ('stringLength', TagPainter(style, stringLength: 30)),
        ('twoStrings', TagPainter(style, twoStrings: true)),
        ('seed', TagPainter(style, seed: 8)),
        ('accent', TagPainter(style, accent: c.lamp)),
        ('radius', TagPainter(style, radius: 9)),
        ('hanging', TagPainter(style, hanging: false)),
      ],
    ),
    'badge': (BadgePainter(style), [('seed', BadgePainter(style, seed: 13))]),
    'mug': (
      MugPainter(
        style,
        shape: PencilMugShape.straight,
        color: c.cottage,
        patternColor: c.lamp,
      ),
      [
        for (final shape in [PencilMugShape.belly, PencilMugShape.taper])
          (
            'shape $shape',
            MugPainter(
              style,
              shape: shape,
              color: c.cottage,
              patternColor: c.lamp,
            ),
          ),
        (
          'color',
          MugPainter(
            style,
            shape: PencilMugShape.straight,
            color: c.spruce,
            patternColor: c.lamp,
          ),
        ),
        for (final pattern in [
          PencilMugPattern.band,
          PencilMugPattern.dots,
          PencilMugPattern.stripe,
        ])
          (
            'pattern $pattern',
            MugPainter(
              style,
              shape: PencilMugShape.straight,
              color: c.cottage,
              pattern: pattern,
              patternColor: c.lamp,
            ),
          ),
        (
          'patternColor',
          MugPainter(
            style,
            shape: PencilMugShape.straight,
            color: c.cottage,
            pattern: PencilMugPattern.band,
            patternColor: c.heart,
          ),
        ),
        (
          'dieCut',
          MugPainter(
            style,
            shape: PencilMugShape.straight,
            color: c.cottage,
            patternColor: c.lamp,
            dieCut: true,
          ),
        ),
      ],
    ),
    'field': (
      FieldPainter(style),
      [
        ('seed', FieldPainter(style, seed: 3)),
        ('focused', FieldPainter(style, focused: true)),
        ('slip', FieldPainter(style, slip: true)),
      ],
    ),
    'mugPrint': (
      MugPrintPainter(style),
      [('seed', MugPrintPainter(style, seed: 5))],
    ),
    'critter': (
      CritterPainter(style, kind: PencilCritterKind.catSleeping),
      [
        for (final kind in PencilCritterKind.values.skip(1))
          ('kind $kind', CritterPainter(style, kind: kind)),
        (
          'seed',
          CritterPainter(style, kind: PencilCritterKind.catSleeping, seed: 32),
        ),
      ],
    ),
    'tree': (
      TreePainter(style, kind: PencilTreeKind.birch),
      [
        ('kind spruce', TreePainter(style, kind: PencilTreeKind.spruce)),
        ('seed', TreePainter(style, kind: PencilTreeKind.birch, seed: 42)),
      ],
    ),
    'navStrip': (
      NavStripPainter(style),
      [('seed', NavStripPainter(style, seed: 5))],
    ),
    'navMark': (
      NavMarkPainter(style),
      [('seed', NavMarkPainter(style, seed: 9))],
    ),
    'switch': (
      SwitchTrackPainter(style, on: false, accent: c.spruce),
      [
        ('on', SwitchTrackPainter(style, on: true, accent: c.spruce)),
        ('accent', SwitchTrackPainter(style, on: false, accent: c.lavender)),
        (
          'seed',
          SwitchTrackPainter(style, on: false, accent: c.spruce, seed: 5),
        ),
        (
          'focused',
          SwitchTrackPainter(style, on: false, accent: c.spruce, focused: true),
        ),
      ],
    ),
    'thumb': (
      ThumbPainter(style, accent: c.spruce),
      [
        ('accent', ThumbPainter(style, accent: c.lavender)),
        ('seed', ThumbPainter(style, accent: c.spruce, seed: 7)),
      ],
    ),
    'tick': (TickPainter(style), const []),
    'note': (
      NotePainter(style, paper: c.noteFill(PencilTint.lamp)),
      [
        ('paper', NotePainter(style, paper: c.noteFill(PencilTint.spruce))),
        (
          'seed',
          NotePainter(style, paper: c.noteFill(PencilTint.lamp), seed: 16),
        ),
        (
          'tape',
          NotePainter(style, paper: c.noteFill(PencilTint.lamp), tape: false),
        ),
      ],
    ),
    'photoPlate': (
      PhotoPlatePainter(style),
      [('seed', PhotoPlatePainter(style, seed: 3))],
    ),
    'photoLine': (
      PhotoLinePainter(style),
      [('seed', PhotoLinePainter(style, seed: 3))],
    ),
    'radioMark': (
      RadioMarkPainter(style, selected: false),
      [
        ('selected', RadioMarkPainter(style, selected: true)),
        ('seed', RadioMarkPainter(style, selected: false, seed: 18)),
      ],
    ),
    'doodle': (
      DoodlePainter(style, kind: PencilDoodleKind.steam),
      [
        ('kind stars', DoodlePainter(style, kind: PencilDoodleKind.stars)),
        (
          'kind sleepyFace',
          DoodlePainter(style, kind: PencilDoodleKind.sleepyFace),
        ),
        for (final kind in PencilDoodleKind.notes)
          ('kind $kind', DoodlePainter(style, kind: kind)),
        ('seed', DoodlePainter(style, kind: PencilDoodleKind.steam, seed: 24)),
        (
          'mugShape',
          DoodlePainter(
            style,
            kind: PencilDoodleKind.steam,
            mugShape: PencilMugShape.taper,
          ),
        ),
      ],
    ),
  };
}
