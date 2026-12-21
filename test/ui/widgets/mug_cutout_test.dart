import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/collection_scope.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/widgets/cutout_tone.dart';
import 'package:mukihylly/ui/widgets/mug_image.dart';
import 'package:mukihylly/ui/widgets/mug_picture.dart';

import '../../helpers/fake_camera_gateway.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/fake_pipeline.dart';
import '../../helpers/fixture_catalog.dart';

const double size = 100;

Widget host(Widget child, {ThemeData? theme, double pixelRatio = 2}) =>
    MaterialApp(
      theme: theme ?? AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(devicePixelRatio: pixelRatio),
        child: Align(alignment: Alignment.topLeft, child: child),
      ),
    );

Future<MemoryImage> picture(WidgetTester tester) async {
  final provider = await tester.runAsync(() async {
    final image = await createTestImage(width: 32, height: 32, cache: false);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return MemoryImage(data!.buffer.asUint8List());
  });
  return provider!;
}

Finder inImage(Finder matching) =>
    find.descendant(of: find.byType(MugImage), matching: matching);

/// The one box that paints the cut-out.
Finder get cutBox => inImage(find.byType(DecoratedBox));

/// The picture box decoration (the frame of a list row has none).
DecorationImage drawn(WidgetTester tester) => tester
    .widgetList<DecoratedBox>(cutBox)
    .map((b) => (b.decoration as BoxDecoration).image)
    .whereType<DecorationImage>()
    .single;

/// Pumps and lets a failing picture report its failure.
Future<void> pumpAndFail(WidgetTester tester, Widget widget) async {
  await tester.pumpWidget(widget);
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await tester.pump();
}

void main() {
  tearDown(() {
    imageCache.clear();
    imageCache.clearLiveImages();
  });

  group('MugImage cutout', () {
    testWidgets('draws bare: no print card, no clip', (tester) async {
      final image = await picture(tester);

      await tester.pumpWidget(
        host(MugImage(image: image, size: size, print: true, cutout: true)),
      );

      expect(find.byType(PencilMugPrint), findsNothing);
      expect(inImage(find.byType(ClipRRect)), findsNothing);
      expect(cutBox, findsOneWidget);
    });

    testWidgets('stands in the footprint of the pencil mug', (tester) async {
      final image = await picture(tester);

      await tester.pumpWidget(
        host(MugImage(image: image, size: size, print: true, cutout: true)),
      );

      const side = size - PencilPopUp.mugSlotRoom;
      expect(tester.getSize(find.byType(MugImage)), const Size.square(size));
      expect(tester.getSize(cutBox), const Size.square(side));
      expect(tester.getTopLeft(cutBox), const Offset(4, 0));
      expect(drawn(tester).fit, BoxFit.contain);
    });

    testWidgets('a close cut has its shadow under the foot, a paper one none', (
      tester,
    ) async {
      final image = await picture(tester);
      const foot = (left: 0.2, right: 0.6, row: 0.98);
      final shadow = inImage(
        find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is FootShadowPainter,
        ),
      );

      await tester.pumpWidget(
        host(MugImage(image: image, size: size, print: true, cutout: true)),
      );
      expect(shadow, findsNothing);

      await tester.pumpWidget(
        host(
          MugImage(
            image: image,
            size: size,
            print: true,
            cutout: true,
            foot: foot,
          ),
        ),
      );
      expect(shadow, findsOneWidget);
      expect(find.byType(PencilMugPrint), findsNothing);
      // The picture is not moved or resized by it.
      expect(
        tester.getSize(cutBox),
        const Size.square(size - PencilPopUp.mugSlotRoom),
      );
      expect(tester.getSize(shadow), tester.getSize(cutBox));
    });

    testWidgets('a close cut is lit by the lamp at night, lighter than paper', (
      tester,
    ) async {
      final image = await picture(tester);
      await tester.pumpWidget(
        host(
          MugImage(
            image: image,
            size: size,
            cutout: true,
            foot: (left: 0.2, right: 0.6, row: 0.98),
          ),
          theme: AppTheme.dark,
        ),
      );
      // Also without `print` it leaves the room for its shadow.
      expect(
        tester.getSize(cutBox),
        const Size.square(size - PencilPopUp.mugSlotRoom),
      );
      final china = cutoutFilter(owned: true, dark: true, china: true);
      expect(drawn(tester).colorFilter, china);
      expect(china, isNot(cutoutFilter(owned: true, dark: true)));
      expect(cutoutFilter(owned: true, dark: false, china: true), isNull);
    });

    testWidgets('without print it fills the whole square', (tester) async {
      final image = await picture(tester);

      await tester.pumpWidget(
        host(MugImage(image: image, size: size, cutout: true)),
      );

      expect(tester.getSize(cutBox), const Size.square(size));
      expect(find.byType(PencilMugPrint), findsNothing);
    });

    testWidgets('decodes at the footprint, times the pixel ratio', (
      tester,
    ) async {
      final image = await picture(tester);

      await tester.pumpWidget(
        host(
          MugImage(image: image, size: size, print: true, cutout: true),
          pixelRatio: 3,
        ),
      );

      final resize = drawn(tester).image;
      expect(resize, isA<ResizeImage>());
      resize as ResizeImage;
      expect((resize.width, resize.height), (276, 276));
      expect(resize.policy, ResizeImagePolicy.fit);
      expect(resize.imageProvider, same(image));
    });

    testWidgets('a plain picture with print still sits on the print card', (
      tester,
    ) async {
      final image = await picture(tester);

      await tester.pumpWidget(
        host(MugImage(image: image, size: size, print: true)),
      );

      expect(find.byType(PencilMugPrint), findsOneWidget);
    });

    testWidgets('no image shows the placeholder, cutout or not', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          const MugImage(image: null, size: size, print: true, cutout: true),
        ),
      );

      expect(find.byType(PencilIcon), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('a broken cut-out shows the placeholder', (tester) async {
      final broken = MemoryImage(Uint8List.fromList([1, 2, 3]));

      await pumpAndFail(
        tester,
        host(MugImage(image: broken, size: size, print: true, cutout: true)),
      );

      expect(find.byType(PencilIcon), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('by day an owned picture has no filter at all', (tester) async {
      final image = await picture(tester);

      await tester.pumpWidget(
        host(MugImage(image: image, size: size, print: true, cutout: true)),
      );

      expect(drawn(tester).colorFilter, isNull);
    });

    testWidgets('at night one filter darkens the paper', (tester) async {
      final image = await picture(tester);

      await tester.pumpWidget(
        host(
          MugImage(image: image, size: size, print: true, cutout: true),
          theme: AppTheme.dark,
        ),
      );

      expect(drawn(tester).colorFilter, cutoutFilter(owned: true, dark: true));
      expect(drawn(tester).colorFilter, isNotNull);
    });

    testWidgets('a greyed picture has the grey filter, by day and at night', (
      tester,
    ) async {
      final image = await picture(tester);

      for (final (theme, dark) in [
        (AppTheme.light, false),
        (AppTheme.dark, true),
      ]) {
        await tester.pumpWidget(
          host(
            MugImage(
              image: image,
              size: size,
              print: true,
              cutout: true,
              greyed: true,
            ),
            theme: theme,
          ),
        );
        await tester.pump(const Duration(seconds: 1));

        expect(
          drawn(tester).colorFilter,
          cutoutFilter(owned: false, dark: dark),
          reason: dark ? 'night' : 'day',
        );
      }
      expect(
        cutoutFilter(owned: false, dark: false),
        isNot(cutoutFilter(owned: false, dark: true)),
      );
    });

    testWidgets('a plain picture on its print card is greyed too', (
      tester,
    ) async {
      final image = await picture(tester);

      await tester.pumpWidget(
        host(MugImage(image: image, size: size, print: true, greyed: true)),
      );

      expect(find.byType(PencilMugPrint), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(
        drawn(tester).colorFilter,
        cutoutFilter(owned: false, dark: false),
      );
    });

    testWidgets('a plain picture in a list row is greyed, and not when owned', (
      tester,
    ) async {
      final image = await picture(tester);

      await tester.pumpWidget(
        host(MugImage(image: image, size: size, greyed: true)),
      );
      expect(
        drawn(tester).colorFilter,
        cutoutFilter(owned: false, dark: false),
      );
      expect(inImage(find.byType(ClipRRect)), findsOneWidget);

      await tester.pumpWidget(host(MugImage(image: image, size: size)));
      expect(find.byType(Image), findsOneWidget, reason: 'owned: plain Image');
      expect(
        tester
            .widgetList<DecoratedBox>(cutBox)
            .map((b) => (b.decoration as BoxDecoration).image),
        everyElement(isNull),
      );
    });

    testWidgets('a plain greyed picture that fails shows the placeholder', (
      tester,
    ) async {
      final broken = MemoryImage(Uint8List.fromList([1, 2, 3]));

      await pumpAndFail(
        tester,
        host(MugImage(image: broken, size: size, print: true, greyed: true)),
      );

      expect(find.byType(PencilIcon), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('costs no extra layer: no opacity, filter or shader widget', (
      tester,
    ) async {
      final image = await picture(tester);

      await tester.pumpWidget(
        host(
          MugImage(
            image: image,
            size: size,
            print: true,
            cutout: true,
            greyed: true,
          ),
          theme: AppTheme.dark,
        ),
      );

      for (final type in [
        Opacity,
        ColorFiltered,
        ShaderMask,
        BackdropFilter,
        ImageFiltered,
      ]) {
        expect(inImage(find.byType(type)), findsNothing, reason: '$type');
      }
    });
  });

  group('cutoutMatrix', () {
    /// What the matrix does to one colour (0 to 255 per channel).
    List<double> apply(List<double> m, List<double> c) => [
      for (var row = 0; row < 3; row++)
        m[row * 5] * c[0] +
            m[row * 5 + 1] * c[1] +
            m[row * 5 + 2] * c[2] +
            m[row * 5 + 4],
    ];

    double spread(List<double> c) =>
        c.reduce((a, b) => a > b ? a : b) - c.reduce((a, b) => a < b ? a : b);

    test('an owned mug by day has no matrix', () {
      expect(cutoutMatrix(owned: true, dark: false), isNull);
      expect(cutoutFilter(owned: true, dark: false), isNull);
    });

    test('a mug that is not owned loses almost all its colour', () {
      final m = cutoutMatrix(owned: false, dark: false)!;
      const red = [200.0, 40.0, 40.0];
      final out = apply(m, red);

      expect(m, hasLength(20));
      expect(spread(out), lessThan(spread(red) * 0.2));
      expect(spread(out), greaterThan(0), reason: 'a trace of colour stays');
      // Alpha row is the identity: the cut is as baked.
      expect(m.sublist(15), [0, 0, 0, 1, 0]);
    });

    test('grey is faded toward the paper tone, not darkened', () {
      final m = cutoutMatrix(owned: false, dark: false)!;
      final black = apply(m, [0, 0, 0]);
      final white = apply(m, [255, 255, 255]);

      for (final v in black) {
        expect(v, greaterThan(20), reason: 'black lifts toward the paper');
      }
      for (var i = 0; i < 3; i++) {
        expect(white[i], lessThanOrEqualTo(255.0));
        expect(white[i], greaterThan(200));
      }
    });

    test('at night the picture is multiplied down, owned or not', () {
      const paper = [233.0, 225.0, 207.0];
      final day = apply(cutoutMatrix(owned: false, dark: false)!, paper);
      final night = apply(cutoutMatrix(owned: false, dark: true)!, paper);
      final ownedNight = apply(cutoutMatrix(owned: true, dark: true)!, paper);

      for (var i = 0; i < 3; i++) {
        expect(night[i], lessThan(day[i]));
      }
      expect(ownedNight[0], closeTo(233 * BookTokens.cutoutNightTint.r, 0.01));
      expect(ownedNight[2], closeTo(207 * BookTokens.cutoutNightTint.b, 0.01));
    });

    test('the filters are made once', () {
      expect(
        identical(
          cutoutFilter(owned: false, dark: false),
          cutoutFilter(owned: false, dark: false),
        ),
        isTrue,
      );
    });
  });

  group('MugPicture with the own photo', () {
    late Directory docs;

    setUp(() => docs = Directory.systemTemp.createTempSync('cutout_docs'));
    tearDown(() => docs.deleteSync(recursive: true));

    Future<void> pump(
      WidgetTester tester,
      Map<String, Object?> extra, {
      Mark mark = Mark.owned,
      bool dieCut = true,
    }) async {
      final store = fakeCollection(
        entries: {
          'alpha': CollectionEntry(
            mark: mark,
            added: DateTime(2026, 12, 1),
            photo: 'photos/alpha.png',
            photoAt: 1,
            extra: extra,
          ),
        },
      );
      await tester.pumpWidget(
        CaptureScope(
          services: CaptureServices(
            photos: PhotoStore(docs),
            pipeline: FakePipeline(),
            camera: FakeCameraGateway.new,
          ),
          child: MaterialApp(
            theme: AppTheme.light,
            home: CollectionScope(
              store: store,
              child: MugPicture(
                mug: fixtureCatalog().mugs[0],
                size: size,
                dieCut: dieCut,
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('a photo flagged as a cut-out is drawn bare', (tester) async {
      await pump(tester, {'photoCutout': true});

      final mug = tester.widget<MugImage>(find.byType(MugImage));
      expect(mug.cutout, isTrue);
      expect(mug.greyed, isFalse, reason: 'an own photo is never greyed');
      expect(find.byType(PencilMugPrint), findsNothing);
    });

    testWidgets('a photo with no flag keeps the print card', (tester) async {
      await pump(tester, const {});

      expect(tester.widget<MugImage>(find.byType(MugImage)).cutout, isFalse);
      expect(find.byType(PencilMugPrint), findsOneWidget);
    });

    testWidgets('the flag works in a list row without the die-cut look', (
      tester,
    ) async {
      await pump(tester, {'photoCutout': true}, dieCut: false);

      expect(tester.widget<MugImage>(find.byType(MugImage)).cutout, isTrue);
      expect(tester.getSize(cutBox), const Size.square(size));
    });

    testWidgets('a wishlist mug shows no photo, flagged or not', (
      tester,
    ) async {
      await pump(tester, {'photoCutout': true}, mark: Mark.wishlist);

      expect(find.byType(MugImage), findsNothing);
      expect(find.byType(PencilMug), findsOneWidget);
    });
  });
}
