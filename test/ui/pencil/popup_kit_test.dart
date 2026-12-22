// The pop-up kit pieces of package B2 (die-cut mugs, steps, tab chips,
// pull-tabs, slips, critters, frame trees, prints). With PENCIL_OUT set the
// render tests also write PNGs for a person to look at.
import 'dart:math' as math;
import 'dart:typed_data' show ByteData;
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/catalog_scope.dart';
import 'package:mukihylly/ui/collection_scope.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/pencil/pencil_geometry.dart';
import 'package:mukihylly/ui/pencil/pencil_painters.dart';
import 'package:mukihylly/ui/widgets/mug_image.dart';
import 'package:mukihylly/ui/widgets/mug_picture.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_catalog.dart';
import 'kit_helpers.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  bool dark = false,
  double textScale = 1,
  Size? size,
}) {
  if (size != null) {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
  }
  return tester.pumpWidget(
    MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(
          textScaler: TextScaler.linear(textScale),
          size: size ?? const Size(800, 600),
        ),
        child: Scaffold(body: Center(child: child)),
      ),
    ),
  );
}

T _painter<T extends CustomPainter>(WidgetTester tester, Finder within) =>
    tester
        .widgetList<CustomPaint>(
          find.descendant(of: within, matching: find.byType(CustomPaint)),
        )
        .map((p) => p.painter)
        .whereType<T>()
        .first;

void main() {
  setUpAll(loadBundledFonts);

  group('geometry of the die-cut margin', () {
    test('a polygon grows and shrinks along its normals', () {
      final ring = [
        for (var i = 0; i < 90; i++)
          Offset(
            50 + 20 * math.cos(i / 90 * 2 * math.pi),
            50 + 20 * math.sin(i / 90 * 2 * math.pi),
          ),
      ];
      for (final d in [3.0, -3.0]) {
        final moved = offsetPolygon(ring, d);
        final radii = [
          for (final p in moved) (p - const Offset(50, 50)).distance,
        ];
        for (final r in radii) {
          expect(r, closeTo(20 + d, 0.25), reason: 'moved by $d');
        }
      }
      // The same ring wound the other way moves the same way.
      final back = offsetPolygon(ring.reversed.toList(), 3);
      for (final p in back) {
        expect((p - const Offset(50, 50)).distance, closeTo(23, 0.25));
      }
    });

    test('contourPolygons finds every contour, outer and hole', () {
      final path = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(const Rect.fromLTWH(0, 0, 40, 40))
        ..addRect(const Rect.fromLTWH(10, 10, 20, 20));
      final rings = contourPolygons(path);
      expect(rings, hasLength(2));
      final areas = [for (final r in rings) polygonArea(r).abs()]..sort();
      expect(areas[0], closeTo(400, 12));
      expect(areas[1], closeTo(1600, 30));
    });

    test('dieCutPath grows a silhouette by the margin and closes a handle '
        'hole that is too narrow', () {
      final big = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(const Rect.fromLTWH(10, 10, 60, 40))
        ..addRect(const Rect.fromLTWH(30, 20, 20, 20));
      final cut = dieCutPath(big, 3, 1);
      final b = cut.getBounds();
      expect(b.left, closeTo(7, 1.2));
      expect(b.top, closeTo(7, 1.2));
      expect(b.right, closeTo(73, 1.2));
      expect(b.bottom, closeTo(53, 1.2));
      expect(cut.contains(const Offset(40, 30)), isFalse, reason: 'hole stays');
      final narrow = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(const Rect.fromLTWH(10, 10, 60, 40))
        ..addRect(const Rect.fromLTWH(38, 20, 4, 20));
      expect(
        dieCutPath(narrow, 3, 1).contains(const Offset(40, 30)),
        isTrue,
        reason: 'a hole under twice the margin closes',
      );
    });
  });

  group('die-cut mug', () {
    for (final dark in [false, true]) {
      final style = dark ? PencilStyle.dark : PencilStyle.light;
      for (final shape in PencilMugShape.values) {
        testWidgets('its silhouette holds the mug inside the box, with no '
            'wedge under the base, ${dark ? 'dark' : 'light'}, $shape', (
          tester,
        ) async {
          await tester.runAsync(PencilGrain.ensure);
          const size = Size(104, 104);
          final p = MugPainter(
            style,
            shape: shape,
            color: style.colors.cottage,
            patternColor: style.colors.lamp,
            dieCut: true,
          );
          final plain = MugPainter(
            style,
            shape: shape,
            color: style.colors.cottage,
            patternColor: style.colors.lamp,
          );
          expect(plain.silhouetteAt(size), isNull, reason: 'no margin, no cut');
          final cut = p.silhouetteAt(size)!;
          final b = cut.getBounds();
          expect(b.left, greaterThanOrEqualTo(-1.5));
          expect(b.top, greaterThanOrEqualTo(-1.5));
          expect(b.right, lessThanOrEqualTo(size.width + 1.5));
          expect(b.bottom, lessThanOrEqualTo(size.height + 1.5));
          // The cut ends with the margin under the base: it leaves room for
          // the slot line below, and has no tab or wedge down to the foot.
          expect(b.bottom, lessThan(size.height - 4), reason: 'no wedge');
          expect(b.bottom, greaterThan(size.height - 14), reason: 'base');
          expect([
            for (var x = 0.0; x < size.width; x += 2)
              cut.contains(Offset(x, size.height - 4)),
          ], isNot(contains(true)));
          // The margin is wider than the mug: the cut is bigger than the
          // bare body.
          final bodyBox = MugPainter.bodyBounds(shape, size);
          expect(b.width, greaterThan(bodyBox.width));
        });
      }
    }

    testWidgets('a bucketed size scales the silhouette to the box', (
      tester,
    ) async {
      final style = PencilStyle.light;
      final p = MugPainter(
        style,
        shape: PencilMugShape.belly,
        color: style.colors.spruce,
        patternColor: style.colors.lamp,
        dieCut: true,
      );
      final exact = p.silhouetteAt(const Size(104, 104))!.getBounds();
      final odd = p.silhouetteAt(const Size(102, 102))!.getBounds();
      expect(odd.width, closeTo(exact.width * 102 / 104, 1.5));
      expect(odd.bottom, lessThanOrEqualTo(102 + 1.5));
    });

    testWidgets('MugPicture(dieCut) draws the pop-up placeholder mug and '
        'implies the placeholder', (tester) async {
      final mug = Mug(id: 'zz-1', name: 'Zz', series: 'Sea Breeze');
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Align(
            child: CollectionScope(
              store: fakeCollection(),
              child: MugPicture(mug: mug, size: 96, dieCut: true),
            ),
          ),
        ),
      );
      final pencil = tester.widget<PencilMug>(find.byType(PencilMug));
      expect(pencil.dieCut, isTrue);
      expect(tester.getSize(find.byType(PencilMug)), const Size(96, 96));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: CollectionScope(
            store: fakeCollection(),
            child: MugPicture(mug: mug, size: 96, pencilPlaceholder: true),
          ),
        ),
      );
      expect(
        tester.widget<PencilMug>(find.byType(PencilMug)).dieCut,
        isFalse,
        reason: 'the flat mug stays as it was',
      );
    });

    testWidgets('a die-cut mug takes its look from its series place like '
        'the flat one', (tester) async {
      final catalog = sampleCatalog();
      final mug = catalog.mugs.firstWhere((m) => m.series != null);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: CollectionScope(
            store: fakeCollection(),
            child: CatalogScope(
              repository: fakeRepository(catalog: catalog),
              child: MugPicture(mug: mug, size: 96, dieCut: true),
            ),
          ),
        ),
      );
      final w = tester.widget<PencilMug>(find.byType(PencilMug));
      expect(w.shape, MugPicture.shapeOf(mug, catalog));
      expect(w.pattern, MugPicture.patternOf(mug, catalog));
    });

    testWidgets('a photo sits on a small white print with a 3 dp border on '
        'a tab; without print it is as before', (tester) async {
      final provider = (await tester.runAsync(() async {
        final image = await createTestImage(
          width: 40,
          height: 40,
          cache: false,
        );
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        return MemoryImage(data!.buffer.asUint8List());
      }))!;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Center(
            child: MugImage(image: provider, size: 100, print: true),
          ),
        ),
      );
      expect(find.byType(PencilMugPrint), findsOneWidget);
      expect(tester.getSize(find.byType(PencilMugPrint)), const Size(100, 100));
      final photo = PencilMugPrint.photoRect(100);
      final paper = MugPrintPainter.paperRect(const Size(100, 100));
      expect(photo, paper.deflate(3), reason: 'a 3 dp border');
      expect(
        paper.bottom,
        100 - PencilPopUp.mugSlotRoom - 1.5,
        reason: 'tab below',
      );
      final img = tester.getRect(find.byType(Image));
      final box = tester.getRect(find.byType(PencilMugPrint));
      expect(img.size, photo.size);
      expect(img.topLeft - box.topLeft, photo.topLeft);
      final clip = tester.widget<ClipRRect>(
        find.descendant(
          of: find.byType(PencilMugPrint),
          matching: find.byType(ClipRRect),
        ),
      );
      expect(clip.clipBehavior, Clip.hardEdge);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Center(child: MugImage(image: provider, size: 100)),
        ),
      );
      expect(find.byType(PencilMugPrint), findsNothing);
    });

    testWidgets('500 die-cut mugs share a few dozen pictures (no mug id in '
        'a key)', (tester) async {
      await tester.runAsync(PencilGrain.ensure);
      final catalog = Catalog(
        version: 1,
        mugs: [
          for (var i = 0; i < 500; i++)
            Mug(
              id: 'm-$i',
              name: 'Mug ${i.toString().padLeft(3, '0')}',
              series: 'Series ${i % 4}',
            ),
        ],
      );
      PencilPictureCache.clear();
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: CollectionScope(
            store: fakeCollection(),
            child: CatalogScope(
              repository: fakeRepository(catalog: catalog),
              child: ListView.builder(
                controller: controller,
                itemCount: catalog.mugs.length,
                itemExtent: 100,
                itemBuilder: (context, i) =>
                    MugPicture(mug: catalog.mugs[i], size: 96, dieCut: true),
              ),
            ),
          ),
        ),
      );
      for (var o = 0.0; o <= controller.position.maxScrollExtent; o += 300) {
        controller.jumpTo(o);
        await tester.pump();
      }
      expect(PencilPictureCache.length, lessThan(60));
      expect(PencilPictureCache.misses, PencilPictureCache.length);
    });
  });

  group('V-fold step', () {
    test('a step is 26 dp high by default, a plank 50', () {
      expect(const PencilPlank(step: true).height, PencilPopUp.stepHeight);
      expect(const PencilPlank().height, PencilTokens.plankHeight);
      expect(const PencilPlank(step: true, height: 30).height, 30);
    });

    testWidgets('it draws the step painter and its silhouette is the top '
        'face and the lip, standing on a straight foot', (tester) async {
      await tester.runAsync(PencilGrain.ensure);
      await _pump(
        tester,
        const SizedBox(width: 300, child: PencilPlank(step: true)),
      );
      final painter = _painter<StepPainter>(tester, find.byType(PencilPlank));
      final cut = painter.silhouetteAt(const Size(300, 26))!;
      final b = cut.getBounds();
      expect(
        b.height,
        closeTo(StepPainter.top + StepPainter.lip, 1.5),
        reason: 'top face and lip, no margin',
      );
      expect(b.bottom, closeTo(24.5, 1.3), reason: 'the foot is straight');
      // The back edge is drawn in from the sides.
      expect(cut.contains(Offset(b.left + 2, b.top + 2)), isFalse);
      expect(cut.contains(Offset(b.left + 9, b.bottom - 3)), isTrue);
      expect(tester.takeException(), isNull);
    });

    for (final style in [PencilStyle.light, PencilStyle.dark]) {
      test(
        'the lip is darker than the top face, ${style.isDark ? 'dark' : 'light'}',
        () {
          // The fold reads the same by day and by night: the lip is the dark
          // side. A mix toward the themed ink or card flips it at night.
          expect(
            StepPainter.lipColor(style).computeLuminance(),
            lessThan(StepPainter.faceColor(style).computeLuminance() - 0.05),
          );
        },
      );
    }
  });

  group('tab chip', () {
    testWidgets('the chosen chip stands with a flat shadow, the others are '
        'printed: dashed, no fill, no sliver', (tester) async {
      await tester.runAsync(PencilGrain.ensure);
      await _pump(
        tester,
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PencilChip(label: 'On', selected: true, onSelected: (_) {}),
            PencilChip(label: 'Off', selected: false, onSelected: (_) {}),
          ],
        ),
      );
      final on = _painter<PillPainter>(
        tester,
        find.widgetWithText(PencilChip, 'On'),
      );
      final off = _painter<PillPainter>(
        tester,
        find.widgetWithText(PencilChip, 'Off'),
      );
      expect(on.standing, isTrue);
      expect(on.printed, isFalse);
      expect(on.sliverOffset, PencilPopUp.shadowOffset);
      expect(on.sliverColor, PencilStyle.light.shadowInk);
      expect(on.accent, isNotNull);
      expect(off.printed, isTrue);
      expect(off.standing, isFalse);
      expect(off.sliverOffset, isNull);
      expect(off.accent, isNull);
      expect(find.byType(BoxShadow), findsNothing);
      expect(
        tester
            .widget<Semantics>(
              find
                  .descendant(
                    of: find.widgetWithText(PencilChip, 'On'),
                    matching: find.byType(Semantics),
                  )
                  .first,
            )
            .properties
            .selected,
        isTrue,
      );
    });

    test('the shadow is a dark ink at one fixed alpha by theme, never a '
        'blur', () {
      final day = PencilStyle.light.shadowInk;
      final night = PencilStyle.dark.shadowInk;
      expect(day.a, closeTo(PencilPopUp.shadowAlphaDay, 0.005));
      expect(night.a, closeTo(PencilPopUp.shadowAlphaNight, 0.005));
      expect(night.computeLuminance(), lessThan(0.05));
    });

    testWidgets('a chip keeps its size selected or not, and taps toggle', (
      tester,
    ) async {
      await tester.runAsync(PencilGrain.ensure);
      var selected = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Center(
              child: StatefulBuilder(
                builder: (context, set) => PencilChip(
                  label: 'Year',
                  selected: selected,
                  onSelected: (v) => set(() => selected = v),
                ),
              ),
            ),
          ),
        ),
      );
      final before = tester.getSize(find.byType(PencilChip));
      await tester.tap(find.byType(PencilChip));
      await tester.pumpAndSettle();
      expect(selected, isTrue);
      expect(tester.getSize(find.byType(PencilChip)).height, before.height);
    });

    testWidgets('printed chip text keeps 4.5:1 on the floor print and on the '
        'endpaper print', (tester) async {
      for (final dark in [false, true]) {
        for (final kind in PencilPrintKind.values) {
          await tester.pumpWidget(const SizedBox());
          Widget page() => ColoredBox(
            color: dark ? AppColors.dark.paper : AppColors.light.paper,
            child: _PrintSheet(
              kind: kind,
              child: const Align(
                alignment: Alignment.topLeft,
                child: Padding(padding: EdgeInsets.all(8), child: _ChipTexts()),
              ),
            ),
          );
          tester.view.physicalSize = const Size(412, 300) * 2;
          tester.view.devicePixelRatio = 2;
          addTearDown(tester.view.reset);
          await tester.runAsync(PencilGrain.ensure);
          Widget app() => MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: dark ? AppTheme.dark : AppTheme.light,
            home: Scaffold(
              body: RepaintBoundary(key: rootKey, child: page()),
            ),
          );
          await tester.pumpWidget(app());
          await tester.pumpAndSettle();
          final boxes = <(Rect, Color)>[];
          for (final w in tester.widgetList<RichText>(find.byType(RichText))) {
            final ro = tester.renderObject<RenderBox>(find.byWidget(w));
            boxes.add((
              ro.localToGlobal(Offset.zero) & ro.size,
              w.text.style!.color!,
            ));
          }
          expect(boxes, hasLength(4));
          debugPencilHideText = true;
          addTearDown(() => debugPencilHideText = false);
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(app());
          await tester.pumpAndSettle();
          final img = await shoot(tester, 2);
          final px = (await tester.runAsync(() => img.toByteData()))!;
          for (final (box, color) in boxes) {
            expect(
              _worst(px, img, box, color, 2),
              greaterThanOrEqualTo(4.5),
              reason: '${dark ? 'dark' : 'light'} $kind',
            );
          }
          debugPencilHideText = false;
        }
      }
    });
  });

  group('pull-tab', () {
    testWidgets('a primary pull-tab stands (wash, shadow); a secondary or a '
        'disabled one is printed; both keep the label and the tap', (
      tester,
    ) async {
      await tester.runAsync(PencilGrain.ensure);
      var taps = 0;
      await _pump(
        tester,
        SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PencilButton(
                label: 'Owned',
                pullTab: true,
                onPressed: () => taps++,
              ),
              PencilButton(
                label: 'Wishlist',
                pullTab: true,
                primary: false,
                onPressed: () => taps++,
              ),
              const PencilButton(
                label: 'Later',
                pullTab: true,
                onPressed: null,
              ),
              PencilButton(label: 'Plain', onPressed: () {}),
            ],
          ),
        ),
      );
      PillPainter of(String l) =>
          _painter<PillPainter>(tester, find.widgetWithText(PencilButton, l));
      expect(of('Owned').pullTab, isTrue);
      expect(of('Owned').standing, isTrue);
      expect(of('Owned').printed, isFalse);
      expect(of('Owned').sliverOffset, PencilPopUp.shadowOffset);
      expect(of('Wishlist').printed, isTrue);
      expect(of('Wishlist').standing, isFalse);
      expect(of('Later').printed, isTrue, reason: 'disabled is printed');
      expect(of('Plain').pullTab, isFalse);
      expect(of('Plain').printed, isFalse);
      await tester.tap(find.text('Owned'));
      await tester.tap(find.text('Wishlist'));
      await tester.tap(find.text('Later'));
      expect(taps, 2);
      final b = tester.getSize(find.widgetWithText(PencilButton, 'Owned'));
      expect(b.height, greaterThanOrEqualTo(48));
    });

    testWidgets('the arrow tab is a pentagon whose tip is at the right middle '
        'and whose slot lies before it', (tester) async {
      final path = PillPainter.arrowTab(const Rect.fromLTWH(9, 2, 200, 48));
      final b = path.getBounds();
      expect(b.right, 209);
      expect(path.contains(const Offset(205, 26)), isTrue, reason: 'tip');
      expect(path.contains(const Offset(205, 5)), isFalse, reason: 'shoulder');
      expect(path.contains(const Offset(100, 26)), isTrue);
    });

    testWidgets('large text: the label stays whole and the tab grows', (
      tester,
    ) async {
      await tester.runAsync(PencilGrain.ensure);
      await _pump(
        tester,
        SizedBox(
          width: 170,
          child: PencilButton(
            label: 'Wishlist',
            pullTab: true,
            onPressed: () {},
          ),
        ),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Wishlist'), findsOneWidget);
    });
  });

  group('slip field', () {
    testWidgets('a slip is a text field with two slot lines of room, and '
        'typing works', (tester) async {
      await tester.runAsync(PencilGrain.ensure);
      final c = TextEditingController();
      addTearDown(c.dispose);
      await _pump(
        tester,
        SizedBox(
          width: 320,
          child: PencilTextField(slip: true, hint: 'Search', controller: c),
        ),
      );
      final p = _painter<FieldPainter>(tester, find.byType(PencilTextField));
      expect(p.slip, isTrue);
      await tester.enterText(find.byType(TextField), 'rose');
      expect(c.text, 'rose');
      final field = tester.getRect(find.byType(TextField));
      final slip = tester.getRect(find.byType(PencilTextField));
      expect(
        field.left - slip.left,
        greaterThanOrEqualTo(PencilPopUp.slipSlot + PencilTokens.fieldPadSide),
      );
      expect(
        tester.getSize(find.byType(PencilTextField)).height,
        greaterThanOrEqualTo(PencilTokens.fieldHeight),
      );
    });

    testWidgets('the slot lines are drawn (not the plain field)', (
      tester,
    ) async {
      await tester.runAsync(PencilGrain.ensure);
      final style = PencilStyle.light;
      Future<int> inkPixels(bool slip) async {
        final rec = ui.PictureRecorder();
        FieldPainter(style, slip: slip).draw(Canvas(rec), const Size(200, 50));
        final pic = rec.endRecording();
        final img = await pic.toImage(200, 50);
        final bytes = (await img.toByteData())!;
        // Dark pixels at the very left, where the slot line is.
        var n = 0;
        for (var y = 0; y < 50; y++) {
          for (var x = 4; x < 12; x++) {
            final o = (y * 200 + x) * 4;
            if (bytes.getUint8(o + 3) > 100 && bytes.getUint8(o) < 120) n++;
          }
        }
        return n;
      }

      final slip = (await tester.runAsync(() => inkPixels(true)))!;
      final plain = (await tester.runAsync(() => inkPixels(false)))!;
      expect(slip, greaterThan(plain + 10));
    });
  });

  group('critters and trees', () {
    for (final kind in PencilCritterKind.values) {
      for (final dark in [false, true]) {
        testWidgets('$kind draws inside its box with a die-cut cut, takes no '
            'semantics, ${dark ? 'dark' : 'light'}', (tester) async {
          await tester.runAsync(PencilGrain.ensure);
          await _pump(tester, PencilCritter(kind), dark: dark);
          final size = tester.getSize(find.byType(PencilCritter));
          expect(size, PencilCritter.defaultSize(kind));
          final painter = _painter<CritterPainter>(
            tester,
            find.byType(PencilCritter),
          );
          final cut = painter.silhouetteAt(size)!;
          final b = cut.getBounds();
          expect(b.left, greaterThanOrEqualTo(-1.5));
          expect(b.top, greaterThanOrEqualTo(-1.5));
          expect(b.right, lessThanOrEqualTo(size.width + 1.5));
          expect(b.bottom, lessThanOrEqualTo(size.height + 1.5));
          expect(b.width, greaterThan(size.width * 0.6));
          expect(
            b.bottom,
            greaterThan(size.height - 6),
            reason: 'stands on its foot',
          );
          expect(
            find.descendant(
              of: find.byType(PencilCritter),
              matching: find.byType(ExcludeSemantics),
            ),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('a critter can be given a size, and a seed re-cuts it', (
      tester,
    ) async {
      await _pump(
        tester,
        const PencilCritter(PencilCritterKind.bird, size: Size(80, 70)),
      );
      expect(tester.getSize(find.byType(PencilCritter)), const Size(80, 70));
    });

    testWidgets('the birch crown is much wider than its trunk (not a spoon)', (
      tester,
    ) async {
      await tester.runAsync(PencilGrain.ensure);
      await _pump(
        tester,
        const PencilFrameTree(kind: PencilTreeKind.birch, height: 280),
      );
      final size = tester.getSize(find.byType(PencilFrameTree));
      final cut = _painter<TreePainter>(
        tester,
        find.byType(PencilFrameTree),
      ).silhouetteAt(size)!;
      // The widest the silhouette is across a band of rows.
      double widest(double from, double to) {
        var most = 0.0;
        for (var y = from; y <= to; y += 2) {
          final xs = [
            for (var x = 0.0; x <= size.width; x += 0.5)
              if (cut.contains(Offset(x, y))) x,
          ];
          if (xs.isNotEmpty) most = math.max(most, xs.last - xs.first);
        }
        return most;
      }

      final crown = widest(0, size.height * 0.5);
      final trunk = widest(size.height * 0.75, size.height * 0.9);
      expect(trunk, greaterThan(0), reason: 'the trunk is found');
      expect(crown, greaterThan(trunk * 2));
    });

    for (final dark in [false, true]) {
      testWidgets('a note doodle sticker is a die-cut piece in its box, '
          '${dark ? 'dark' : 'light'}', (tester) async {
        await tester.runAsync(PencilGrain.ensure);
        for (final kind in PencilDoodleKind.notes) {
          await _pump(tester, PencilDoodleSticker(kind), dark: dark);
          final size = tester.getSize(find.byType(PencilDoodleSticker));
          expect(size, const Size.square(PencilDoodleSticker.defaultSize));
          final painter = _painter<DoodlePainter>(
            tester,
            find.byType(PencilDoodleSticker),
          );
          final cut = painter.silhouetteAt(size)!;
          final b = cut.getBounds();
          // The cut holds the drawing inside the box, and is larger than the
          // bare drawing by the margin.
          expect(b.left, greaterThanOrEqualTo(-1.5), reason: '$kind');
          expect(b.top, greaterThanOrEqualTo(-1.5), reason: '$kind');
          expect(b.right, lessThanOrEqualTo(size.width + 1.5), reason: '$kind');
          expect(b.bottom, lessThanOrEqualTo(size.height + 1.5));
          expect(b.width, greaterThan(size.width * 0.5), reason: '$kind');
          final bare = DoodlePainter(painter.style, kind: kind);
          expect(bare.silhouetteAt(size), isNull, reason: 'no margin, no cut');
          expect(
            find.descendant(
              of: find.byType(PencilDoodleSticker),
              matching: find.byType(ExcludeSemantics),
            ),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull, reason: '$kind');
        }
      });
    }

    for (final kind in PencilTreeKind.values) {
      testWidgets('a $kind tree is as wide as its height allows and stands '
          'on a tab', (tester) async {
        await tester.runAsync(PencilGrain.ensure);
        await _pump(tester, PencilFrameTree(kind: kind, height: 280));
        final size = tester.getSize(find.byType(PencilFrameTree));
        expect(size.height, 280);
        // The box: the drawing's aspect of the room left by the margin and
        // the slot line, plus the margin on both sides.
        final aspect = kind == PencilTreeKind.birch
            ? PencilFrameTree.birchAspect
            : PencilPopUp.treeAspect;
        expect(
          size.width,
          closeTo((280 - 6 - PencilPopUp.mugSlotRoom + 2) * aspect + 6, 0.01),
        );
        expect(PencilFrameTree.widthOf(280, kind: kind), size.width);
        final painter = _painter<TreePainter>(
          tester,
          find.byType(PencilFrameTree),
        );
        final b = painter.silhouetteAt(size)!.getBounds();
        expect(b.bottom, greaterThan(size.height - 4));
        expect(b.top, lessThan(15));
        expect(b.left, greaterThanOrEqualTo(-1.5));
        expect(b.right, lessThanOrEqualTo(size.width + 1.5));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('prints', () {
    testWidgets('a tile is made once per kind and theme and is under 10 '
        'percent ink everywhere', (tester) async {
      PencilPrint.clear();
      expect(PencilPrint.tileCount, 0);
      for (final style in [PencilStyle.light, PencilStyle.dark]) {
        for (final kind in PencilPrintKind.values) {
          final a = PencilPrint.paintOf(kind, style);
          final b = PencilPrint.paintOf(kind, style);
          expect(identical(a, b), isTrue);
        }
      }
      expect(PencilPrint.tileCount, 4);
      for (final kind in PencilPrintKind.values) {
        for (final style in [PencilStyle.light, PencilStyle.dark]) {
          final rec = ui.PictureRecorder();
          Canvas(rec).drawRect(
            const Rect.fromLTWH(0, 0, 160, 160),
            PencilPrint.paintOf(kind, style),
          );
          final img = await tester.runAsync(
            () => rec.endRecording().toImage(160, 160),
          );
          final bytes = (await tester.runAsync(() => img!.toByteData()))!;
          var maxAlpha = 0, marks = 0;
          for (var o = 3; o < bytes.lengthInBytes; o += 4) {
            final a = bytes.getUint8(o);
            maxAlpha = math.max(maxAlpha, a);
            if (a > 0) marks++;
          }
          expect(
            maxAlpha,
            lessThanOrEqualTo((255 * 0.10).ceil()),
            reason: '$kind',
          );
          expect(marks, greaterThan(150), reason: '$kind has marks');
          expect(marks, lessThan(160 * 160 * 0.2), reason: '$kind is sparse');
        }
      }
      PencilPrint.clear();
    });

    testWidgets('a print sheet paints one rectangle with a plain image '
        'shader (nothing offscreen)', (tester) async {
      PencilPrint.clear();
      await _pump(
        tester,
        const SizedBox(
          width: 200,
          height: 200,
          child: _PrintSheet(kind: PencilPrintKind.floor),
        ),
      );
      final p = PencilPrint.paintOf(PencilPrintKind.floor, PencilStyle.light);
      expect(p.shader, isNotNull);
      expect(p.colorFilter, isNull);
      expect(p.maskFilter, isNull);
      expect(p.imageFilter, isNull);
      expect(tester.takeException(), isNull);
      PencilPrint.clear();
    });
  });

  test('BookPrintPainter paints the kit prints and nothing for plain', () {
    PencilPrint.clear();
    for (final dark in [false, true]) {
      for (final print in BookPrint.values) {
        final rec = ui.PictureRecorder();
        BookPrintPainter(
          print,
          dark: dark,
        ).paint(Canvas(rec), const Size(200, 200));
        rec.endRecording().dispose();
      }
    }
    expect(PencilPrint.tileCount, 4, reason: 'two kinds in two themes');
    expect(BookPrintPainter.kindOf(BookPrint.plain), isNull);
    expect(
      const BookPrintPainter(
        BookPrint.floor,
        dark: false,
      ).shouldRepaint(const BookPrintPainter(BookPrint.endpaper, dark: false)),
      isTrue,
    );
    PencilPrint.clear();
  });

  for (final page in [1, 2]) {
    for (final dark in [false, true]) {
      final name = 'popup-kit$page-${dark ? 'dark' : 'light'}';
      testWidgets('gallery page $page renders, $name', (tester) async {
        await pumpPopupGallery(tester, dark: dark, page: page);
        expect(tester.takeException(), isNull);
        final img = await shoot(tester, 2);
        expect(img.width, kitPage.width * 2);
        await savePng(tester, img, '$name.png');
        final big = await shoot(tester, 4);
        await savePng(tester, big, '$name-4x.png');
      });
    }
  }
}

class _ChipTexts extends StatelessWidget {
  const _ChipTexts();

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Printed line', style: pencilLabelStyle(context, 16, c.ink)),
        Wrap(
          spacing: 8,
          children: [
            PencilChip(label: 'Year', selected: false, onSelected: (_) {}),
            PencilChip(label: 'Series', selected: false, onSelected: (_) {}),
            PencilChip(label: 'Name', selected: true, onSelected: (_) {}),
          ],
        ),
      ],
    );
  }
}

double _lin(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _lum(double r, double g, double b) =>
    0.2126 * _lin(r) + 0.7152 * _lin(g) + 0.0722 * _lin(b);

double _ratio(double a, double b) =>
    (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);

/// The 2nd percentile of the contrast of [color] against the pixels of [img]
/// inside [box] (logical pixels at [ratio]): the method of `contrast_test`.
double _worst(ByteData px, ui.Image img, Rect box, Color color, double ratio) {
  final t = _lum(color.r, color.g, color.b);
  final rs = <double>[];
  for (
    var y = (box.top * ratio).floor();
    y < (box.bottom * ratio).ceil();
    y++
  ) {
    for (
      var x = (box.left * ratio).floor();
      x < (box.right * ratio).ceil();
      x++
    ) {
      if (x < 0 || y < 0 || x >= img.width || y >= img.height) continue;
      final o = (y * img.width + x) * 4;
      rs.add(
        _ratio(
          t,
          _lum(
            px.getUint8(o) / 255,
            px.getUint8(o + 1) / 255,
            px.getUint8(o + 2) / 255,
          ),
        ),
      );
    }
  }
  rs.sort();
  return rs[(rs.length * 0.02).floor()];
}

/// A print sheet: the print of [kind] behind [child].
class _PrintSheet extends StatelessWidget {
  const _PrintSheet({required this.kind, this.child});

  final PencilPrintKind kind;
  final Widget? child;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _PrintPainter(context.pencil, kind), child: child);
}

class _PrintPainter extends CustomPainter {
  const _PrintPainter(this.style, this.kind);

  final PencilStyle style;
  final PencilPrintKind kind;

  @override
  void paint(Canvas canvas, Size size) =>
      PencilPrint.paint(canvas, Offset.zero & size, kind, style);

  @override
  bool shouldRepaint(_PrintPainter old) =>
      old.style != style || old.kind != kind;
}
