// The front strip as a low lip on a page without index tabs (art pass 4,
// finding 3; owner decision O2): 28 dp, cut hard with a die-cut top, no
// prop taller than it, and the list's end room follows the drawn lip. The
// real scene pictures are decoded.
import 'dart:io';
import 'dart:math';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/scene_pick.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/collection_scope.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/scene/scene_diorama.dart';
import 'package:mukihylly/ui/scene/scene_front.dart';
import 'package:mukihylly/ui/scene_scope.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_catalog.dart';

/// Serves the real `scenes.json` and the real scene pictures from disk.
class _SceneBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage(<String, Object>{})!;
    }
    if (!key.startsWith('assets/scenes/')) {
      throw FlutterError('No asset $key in a test');
    }
    return ByteData.sublistView(File(key).readAsBytesSync());
  }
}

Future<void> _decode(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

/// [home] on a 400 x 800 phone in the Snowy Pond scene, the tallest front
/// (about 128 dp reach on this page).
Future<void> _pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  imageCache.clear();
  await tester.pumpWidget(
    DefaultAssetBundle(
      bundle: _SceneBundle(),
      child: CollectionScope(
        store: fakeCollection(
          settings: const AppSettings(scenery: 'pencil-snowy-pond'),
        ),
        child: SceneScope(
          session: SceneSession(random: Random(1)),
          child: MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: home,
          ),
        ),
      ),
    ),
  );
  await _decode(tester);
}

Widget _front(SceneFrontExtent extent, {double? lip}) => Stack(
  children: [
    Positioned.fill(
      child: SceneFront(extent: extent, lip: lip),
    ),
  ],
);

Widget _page({BookTabs? tabs}) => BookPage(
  pageKey: 'lip',
  crease: BookCrease.short,
  header: const BookHeader(title: 'Title'),
  tabs: tabs,
  slivers: const [SliverToBoxAdapter(child: SizedBox(height: 900))],
);

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('a whole front reaches well above the lip', (tester) async {
    final extent = SceneFrontExtent();
    addTearDown(extent.dispose);
    await _pump(tester, _front(extent));
    expect(extent.value, greaterThan(BookTokens.frontLip * 2));
  });

  testWidgets('a lip reports its own height, cuts the strips hard at it and '
      'adds no layer but the clip', (tester) async {
    final extent = SceneFrontExtent();
    addTearDown(extent.dispose);
    await _pump(tester, _front(extent, lip: BookTokens.frontLip));
    expect(extent.value, BookTokens.frontLip);
    final clip = find.descendant(
      of: find.byType(SceneFront),
      matching: find.byType(ClipRect),
    );
    final box = tester.renderObject<RenderClipRect>(clip);
    expect(box.clipBehavior, Clip.hardEdge);
    final cut = box.clipper!.getClip(box.size);
    expect(cut.height, BookTokens.frontLip);
    expect(cut.bottom, box.size.height);
    // A paper foot under the strips: solid page paper over the whole lip,
    // so a see-through strip (Snowy Pond) shows no print or text there.
    final context = tester.element(clip);
    final foot = Rect.fromLTRB(
      0,
      box.size.height - BookTokens.frontLip,
      box.size.width,
      box.size.height,
    );
    expect(
      tester.renderObject(
        find.descendant(of: clip, matching: find.byType(CustomPaint)).first,
      ),
      paints..rect(rect: foot, color: context.appColors.paper),
    );
    // The strips still draw (the ground), under the cut.
    expect(
      find.descendant(
        of: find.byType(SceneFront),
        matching: find.byType(RawImage),
      ),
      findsWidgets,
    );
  });

  testWidgets('a page without tabs gets the lip; Home keeps the whole '
      'front', (tester) async {
    await _pump(tester, _page());
    expect(tester.widget<SceneFront>(find.byType(SceneFront)).lip, 28);
    final inset = SceneFront.insetOf(
      tester.element(find.byType(CustomScrollView)),
    );
    expect(inset, lessThanOrEqualTo(BookTokens.frontLip + 0.01));
    await _pump(
      tester,
      _page(
        tabs: BookTabs(
          selected: 0,
          onSelected: (_) {},
          items: const [BookTabItem(PencilGlyph.mug, 'Shelf', PencilTint.lamp)],
        ),
      ),
    );
    expect(tester.widget<SceneFront>(find.byType(SceneFront)).lip, isNull);
  });
}
