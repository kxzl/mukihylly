import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/widgets/mug_image.dart';

const double size = 100;

/// The square that is drawn: the background of the frame.
final Finder frame = find.descendant(
  of: find.byType(MugImage),
  matching: find.byType(DecoratedBox),
);

Widget host(Widget child, {double pixelRatio = 2}) => MaterialApp(
  theme: AppTheme.light,
  home: MediaQuery(
    data: MediaQueryData(devicePixelRatio: pixelRatio),
    child: Center(child: child),
  ),
);

/// A PNG of the given size, made in memory.
Future<MemoryImage> picture(WidgetTester tester, int width, int height) async {
  final provider = await tester.runAsync(() async {
    final image = await createTestImage(
      width: width,
      height: height,
      cache: false,
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return MemoryImage(data!.buffer.asUint8List());
  });
  return provider!;
}

/// Pumps [widget] and waits until its picture has loaded or failed.
Future<void> pumpAndLoad(WidgetTester tester, Widget widget) async {
  await tester.runAsync(() async {
    await tester.pumpWidget(widget);
    final finder = find.byType(Image);
    await precacheImage(
      tester.widget<Image>(finder).image,
      tester.element(finder),
      onError: (_, _) {},
    );
  });
  await tester.pump();
}

void expectPlaceholder(WidgetTester tester) {
  expect(find.byType(PencilIcon), findsOneWidget);
  expect(tester.getSize(frame), const Size.square(size));
  expect(tester.getSize(find.byType(MugImage)), const Size.square(size));
  expect(tester.getCenter(find.byType(PencilIcon)), tester.getCenter(frame));
  expect(tester.takeException(), isNull);
}

void main() {
  tearDown(() {
    imageCache.clear();
    imageCache.clearLiveImages();
  });

  // Source size, then the decoded size for a box of 100 at pixel ratio 2.
  const sources = {
    'a large square': ((800, 800), (200, 200)),
    'a wide one': ((600, 200), (200, 66)),
    'a tall one': ((200, 600), (66, 200)),
    'a small one': ((20, 10), (20, 10)),
  };

  for (final MapEntry(key: name, value: (source, decoded)) in sources.entries) {
    testWidgets('$name is framed in the same box, undistorted', (tester) async {
      final image = await picture(tester, source.$1, source.$2);

      await pumpAndLoad(tester, host(MugImage(image: image, size: size)));

      expect(tester.getSize(frame), const Size.square(size));
      expect(tester.getSize(find.byType(MugImage)), const Size.square(size));
      expect(tester.getSize(find.byType(RawImage)), const Size.square(size));
      final raw = tester.widget<RawImage>(find.byType(RawImage));
      expect((raw.image!.width, raw.image!.height), decoded);
      expect(raw.fit, BoxFit.contain);
      expect(raw.alignment, Alignment.center);
      expect(find.byType(PencilIcon), findsNothing);
    });
  }

  testWidgets('keeps its square when the parent forces a width', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(ListView(children: const [MugImage(image: null, size: size)])),
    );

    expect(tester.getSize(frame), const Size.square(size));
    expect(
      tester.getCenter(frame).dx,
      tester.getCenter(find.byType(ListView)).dx,
    );
  });

  // Parent size, with one axis smaller than the frame.
  const tight = {'width': Size(60, 120), 'height': Size(120, 60)};

  for (final MapEntry(key: axis, value: parent) in tight.entries) {
    testWidgets('stays square when the parent has less $axis', (tester) async {
      await tester.pumpWidget(
        host(
          SizedBox.fromSize(
            size: parent,
            child: const MugImage(image: null, size: size),
          ),
        ),
      );

      expect(tester.getSize(frame), const Size.square(60));
      expect(tester.getCenter(frame), tester.getCenter(find.byType(MugImage)));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('shows the placeholder for no image', (tester) async {
    await tester.pumpWidget(host(const MugImage(image: null, size: size)));

    expect(find.byType(Image), findsNothing);
    expectPlaceholder(tester);
  });

  testWidgets('shows the placeholder for a broken image', (tester) async {
    final broken = MemoryImage(Uint8List.fromList([1, 2, 3]));

    await pumpAndLoad(tester, host(MugImage(image: broken, size: size)));

    expectPlaceholder(tester);
  });

  testWidgets('shows the placeholder for a missing file', (tester) async {
    final missing = FileImage(File('test/no-such-picture.png'));

    await pumpAndLoad(tester, host(MugImage(image: missing, size: size)));

    expectPlaceholder(tester);
  });

  testWidgets('decodes at the display size, without gaps', (tester) async {
    final source = await picture(tester, 8, 8);

    for (final (pixelRatio, pixels) in [(1.0, 100), (2.625, 263)]) {
      await tester.pumpWidget(
        host(
          MugImage(image: source, size: size),
          pixelRatio: pixelRatio,
        ),
      );

      final image = tester.widget<Image>(find.byType(Image));
      final resize = image.image as ResizeImage;
      expect(resize.imageProvider, same(source));
      expect((resize.width, resize.height), (pixels, pixels));
      expect(resize.policy, ResizeImagePolicy.fit);
      expect(resize.allowUpscaling, isFalse);
      expect(image.gaplessPlayback, isTrue);
    }
  });

  testWidgets(
    'has no fill of its own (it sits on paper), and the theme corners',
    (tester) async {
      final source = await picture(tester, 8, 8);

      await tester.pumpWidget(host(MugImage(image: source, size: size)));

      final decoration =
          tester.widget<DecoratedBox>(frame).decoration as BoxDecoration;
      final corners = BorderRadius.circular(AppRadii.m);
      expect(decoration.color, isNull);
      expect(decoration.borderRadius, corners);
      final clip = tester.widget<ClipRRect>(find.byType(ClipRRect));
      expect(clip.borderRadius, corners);
      expect(clip.clipBehavior, Clip.hardEdge);
    },
  );
}
