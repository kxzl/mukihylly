import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/pencil/pencil_painters.dart' show MugPainter;

import '../../helpers/bundled_fonts.dart';
import '../motion/motion_test_utils.dart';

const _items = [
  BookTabItem(PencilGlyph.mug, 'Shelf', PencilTint.lamp),
  BookTabItem(PencilGlyph.wishlistOutline, 'Not yet owned', PencilTint.heart),
  BookTabItem(PencilGlyph.overview, 'Overview', PencilTint.spruce),
];

/// Home-like: three pages, each with [rows] standing rows of a 40 dp piece
/// and a printed line; [dense]: 80 rows of a 16 dp piece, no text, so far
/// more than the cap are on screen.
class _Home extends StatefulWidget {
  const _Home({this.dense = false});

  final bool dense;

  static const int rows = 30;

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  int index = 0;

  @override
  Widget build(BuildContext context) => BookTurnSwitcher(
    index: index,
    count: 3,
    builder: (context, i) => BookPage(
      pageKey: 'p$i',
      crease: BookCrease.short,
      header: BookHeader(
        title: 'Title$i',
        ribbon: RibbonBookmark(label: 'Settings', onPressed: () {}),
      ),
      tabs: BookTabs(
        selected: index,
        onSelected: (t) => setState(() => index = t),
        items: _items,
      ),
      slivers: [
        SliverList.builder(
          itemCount: widget.dense ? 80 : _Home.rows,
          itemBuilder: (context, row) => widget.dense
              ? StandUp(
                  depth: BookDepth.floor,
                  order: row,
                  child: SizedBox(
                    key: ValueKey('p$i-piece-$row'),
                    height: 16,
                    width: 200,
                  ),
                )
              : Column(
                  children: [
                    StandUp(
                      depth: BookDepth.floor,
                      order: row,
                      child: SizedBox(
                        key: ValueKey('p$i-piece-$row'),
                        height: 40,
                        width: 200,
                      ),
                    ),
                    Text('Row $row of page $i'),
                  ],
                ),
        ),
      ],
    ),
  );
}

Future<void> _pumpHome(
  WidgetTester tester, {
  bool reduced = false,
  bool dense = false,
}) async {
  tester.view.physicalSize = const Size(411, 914);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    motionApp(
      home: _Home(dense: dense),
      reduced: reduced,
    ),
  );
  await tester.pumpAndSettle();
}

/// The pose box of the piece with [key] (the one nearest to it).
RenderMotionPoseBox _boxOf(WidgetTester tester, String key) => tester
    .renderObjectList<RenderMotionPoseBox>(
      find.ancestor(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(MotionPoseBox),
      ),
    )
    .first;

bool _tipped(RenderMotionPoseBox box) =>
    box.mode == MotionPoseMode.play &&
    box.pose.writeTransform(Matrix4.identity(), box.animation.value, box.size);

/// The pose boxes that move their child right now.
List<RenderMotionPoseBox> _moving(WidgetTester tester) => [
  for (final box in poseBoxes(tester))
    if (box.mode == MotionPoseMode.play &&
        box.pose.writeTransform(
          Matrix4.identity(),
          box.animation.value,
          box.size,
        ))
      box,
];

void main() {
  setUpAll(loadBundledFonts);
  tearDown(BookPreview.reset);

  test('fold timings: front first, all within the fold phase, 1 to 30', () {
    for (var n = 1; n <= 30; n++) {
      final first = BookStandUpScope.timingFor(n - 1, n, folding: true);
      final last = BookStandUpScope.timingFor(0, n, folding: true);
      expect(first, isA<FoldTiming>());
      expect((first as FoldTiming).begin, 0, reason: 'front piece first');
      expect((last as FoldTiming).end, lessThanOrEqualTo(1));
      // Standing at the start of the fold (stand 1), flat at its end.
      expect(last.transform(1), 1);
      expect(last.transform(0), 0);
    }
  });

  testWidgets('a change curls the old page away whole and stands exactly 16 '
      'pieces of the new one; the rest stand at once', (tester) async {
    await _pumpHome(tester, dense: true);
    await tester.tap(find.text('Not yet owned'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    // The old page does not fold: it leaves whole, under the curl.
    expect(_tipped(_boxOf(tester, 'p0-piece-0')), isFalse);
    // Stand phase, 60 ms in: no planned piece has finished yet.
    await tester.pump(const Duration(milliseconds: BookMotion.standStart + 60));
    final rising = tester
        .renderObjectList<RenderMotionPoseBox>(
          find.ancestor(
            of: find.byKey(const ValueKey('p1-piece-0')),
            matching: find.byType(MotionPoseBox),
          ),
        )
        .first
        .animation;
    final pieces = [
      for (var row = 0; row < 80; row++)
        if (find.byKey(ValueKey('p1-piece-$row')).evaluate().isNotEmpty)
          (row, _boxOf(tester, 'p1-piece-$row')),
    ];
    // Far more rows are built and on screen than the cap.
    expect(pieces.length, greaterThan(BookTokens.maxMovingPieces + 10));
    final moving = [
      for (final (row, box) in pieces)
        if (identical(box.animation, rising) && _tipped(box)) row,
    ];
    // The wall sign is one of the 16 when it is on the page.
    // A flat shadow is a box of its own, but not a piece of its own.
    final shadows = tester
        .renderObjectList<RenderMotionPoseBox>(
          find.descendant(
            of: find.byType(StandUpShadow),
            matching: find.byType(MotionPoseBox),
          ),
        )
        .toSet();
    final wall = _moving(tester).where(
      (b) =>
          identical(b.animation, rising) &&
          !pieces.any((p) => p.$2 == b) &&
          !shadows.contains(b),
    );
    expect(moving.length + wall.length, BookTokens.maxMovingPieces);
    // The rows past the cap stand, untouched, and they are the front ones.
    final still = [
      for (final (row, box) in pieces)
        if (!_tipped(box)) row,
    ];
    expect(still.length, pieces.length - moving.length);
    expect(still, isNotEmpty);
    expect(still.first, greaterThan(moving.last));
    // They are plain children again: no layer of their own, no image tier.
    for (final (row, box) in pieces) {
      if (still.contains(row)) {
        expect(box.mode, MotionPoseMode.rest, reason: 'row $row');
      }
    }
    await tester.pumpAndSettle();
    expect(_moving(tester), isEmpty);
    for (final box in poseBoxes(tester)) {
      expect(box.mode, MotionPoseMode.rest, reason: 'no layer left at rest');
    }
    for (final snapshot in tester.widgetList<SnapshotWidget>(
      find.byType(SnapshotWidget),
    )) {
      expect(
        snapshot.controller.allowSnapshotting,
        isFalse,
        reason: 'no snapshot left on at rest',
      );
    }
  });

  testWidgets('a piece scrolled in during a change stands at once', (
    tester,
  ) async {
    await _pumpHome(tester, dense: true);
    await tester.tap(find.text('Not yet owned'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump(const Duration(milliseconds: 150));
    // Scroll page 1 far down mid stand-up: rows built now never animate.
    final list = find.byType(Scrollable).hitTestable().first;
    tester.state<ScrollableState>(list).position.jumpTo(900);
    await tester.pump();
    final late = [
      for (var row = 60; row < 80; row++)
        if (find.byKey(ValueKey('p1-piece-$row')).evaluate().isNotEmpty)
          _boxOf(tester, 'p1-piece-$row'),
    ];
    expect(late, isNotEmpty);
    for (final box in late) {
      expect(_tipped(box), isFalse);
    }
    await tester.pumpAndSettle();
  });

  testWidgets('a tab tap during a backward change lands on the new page', (
    tester,
  ) async {
    await _pumpHome(tester);
    final home = tester.state<_HomeState>(find.byType(_Home));
    await tester.tap(find.text('Overview').hitTestable());
    await tester.pumpAndSettle();
    expect(home.index, 2);
    // Back to the first page: that page comes back over the third.
    await tester.tap(find.text('Shelf').hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(home.index, 0);
    expect(
      tester.widgetList<PageCurl>(find.byType(PageCurl)).any((c) => c.active),
      isTrue,
      reason: 'the backward change runs',
    );
    // Its tabs take the tap from the start, on their resting rect.
    await tester.tap(find.text('Not yet owned').hitTestable());
    await tester.pump();
    expect(home.index, 1);
    await tester.pump(const Duration(milliseconds: 60));
    expect(_moving(tester), isNotEmpty, reason: 'a new change runs');
    await tester.pumpAndSettle();
    expect(find.text('Row 0 of page 1').hitTestable(), findsOneWidget);
  });

  testWidgets('a pushed book page folds the page under it, and it stands '
      'again on pop', (tester) async {
    await _pumpHome(tester);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      BookTurnRoute<void>(
        builder: (_) => const BookPage(
          pageKey: 'pushed',
          crease: BookCrease.low,
          header: BookHeader(title: 'Pushed', back: true),
          slivers: [SliverToBoxAdapter(child: Text('pushed body'))],
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    expect(_moving(tester), isNotEmpty, reason: 'the old page folds');
    await tester.pumpAndSettle();
    expect(find.text('pushed body'), findsOneWidget);
    expect(find.text('Back'), findsOneWidget, reason: 'Back is said in words');
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(_moving(tester), isNotEmpty, reason: 'the page stands up again');
    await tester.pumpAndSettle();
    expect(find.text('pushed body'), findsNothing);
    expect(_moving(tester), isEmpty);
    for (final box in poseBoxes(tester)) {
      expect(box.mode, MotionPoseMode.rest);
    }
  });

  testWidgets('a page under a push folds, and on pop stands up as on a page '
      'change, not its fold backwards', (tester) async {
    await tester.pumpWidget(motionApp(home: const SizedBox()));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    // Home is a page route of the app's own (it folds under a push).
    navigator.push(
      BookTurnRoute<void>(
        builder: (_) => const BookPage(
          pageKey: 'under',
          crease: BookCrease.short,
          slivers: [
            SliverToBoxAdapter(
              child: StandUp(
                depth: BookDepth.floor,
                child: SizedBox(width: 100, height: 40),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    BookStandUpScope under() => tester.widget<BookStandUpScope>(
      find.byType(BookStandUpScope, skipOffstage: false).first,
    );
    navigator.push(
      BookTurnRoute<void>(
        builder: (_) => const BookPage(
          pageKey: 'over',
          crease: BookCrease.low,
          slivers: [SliverToBoxAdapter(child: SizedBox(height: 10))],
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(under().folding, isTrue);
    await tester.pumpAndSettle();
    navigator.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(under().folding, isFalse);
    await tester.pumpAndSettle();
  });

  testWidgets('the tapped tab rises into its disc, the others sink back', (
    tester,
  ) async {
    await _pumpHome(tester);
    double lift(String label) =>
        tester.getTopLeft(find.byKey(ValueKey('tab-icon-$label'))).dy;
    final before = lift('Not yet owned');
    final shelf = lift('Shelf');
    await tester.tap(find.text('Not yet owned'));
    await tester.pumpAndSettle();
    expect(lift('Not yet owned'), closeTo(before - BookTokens.tabRise, 0.5));
    expect(lift('Shelf'), closeTo(shelf + BookTokens.tabRise, 0.5));
  });

  testWidgets('reading order: title, ribbon, content, tabs', (tester) async {
    final handle = tester.ensureSemantics();
    await _pumpHome(tester);
    final order = [
      for (final node in tester.semantics.simulatedAccessibilityTraversal())
        node.label,
    ];
    int at(String label) => order.indexWhere((l) => l.contains(label));
    expect(at('Title0'), greaterThanOrEqualTo(0));
    expect(at('Title0'), lessThan(at('Settings')));
    expect(at('Settings'), lessThan(at('Row 0 of page 0')));
    expect(at('Row 0 of page 0'), lessThan(at('Overview')));
    handle.dispose();
  });

  testWidgets('a gag pops in on a change when the seed picks it', (
    tester,
  ) async {
    BookGag.enabled = true;
    addTearDown(() => BookGag.enabled = null);
    const spot = BookGagSpot('end');
    // Find a turn count where page "g" gets the spot.
    var turn = 1;
    while (BookGag.pick('g', turn, const [spot]) == null) {
      turn++;
    }
    BookGag.turns = turn - 1;
    var index = 0;
    late StateSetter set;
    await tester.pumpWidget(
      motionApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            set = setState;
            return BookTurnSwitcher(
              index: index,
              count: 2,
              builder: (context, i) => BookPage(
                pageKey: i == 1 ? 'g' : 'other',
                crease: BookCrease.short,
                gagSpots: const [spot],
                slivers: const [
                  SliverToBoxAdapter(
                    child: BookGag(spot: spot, child: Text('critter')),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    set(() => index = 1);
    await tester.pump();
    await tester.pump();
    await tester.pump(
      const Duration(
        milliseconds: (BookMotion.gagStart + BookMotion.gagEnd) ~/ 2,
      ),
    );
    expect(find.text('critter'), findsOneWidget);
    final pop = tester
        .renderObjectList<RenderMotionPoseBox>(
          find.ancestor(
            of: find.text('critter'),
            matching: find.byType(MotionPoseBox),
          ),
        )
        .first;
    expect(pop.pose, isA<GagPose>());
    expect(pop.mode, MotionPoseMode.play);
    await tester.pumpAndSettle();
    expect(pop.mode, MotionPoseMode.rest);
  });

  test('the image tier stays under its byte cap, and 500 real mugs share '
      'one image per look', () {
    PencilImageCache.clear();
    addTearDown(PencilImageCache.clear);
    ui.Picture draw() {
      final rec = ui.PictureRecorder();
      Canvas(rec).drawRect(
        const Rect.fromLTWH(0, 0, 64, 64),
        Paint()..color = const Color(0xFF884422),
      );
      return rec.endRecording();
    }

    for (var i = 0; i < 500; i++) {
      PencilImageCache.get(('mug', i), const Size(64, 80), 3, draw);
      expect(
        PencilImageCache.bytes,
        lessThanOrEqualTo(BookTokens.imageCacheBytes),
      );
    }
    // Real die-cut mug painters, with the key the kit uses: 500 mugs of 6
    // colours, 3 shapes and 4 patterns are 72 looks, so 72 images.
    PencilImageCache.clear();
    const style = PencilStyle.light;
    final c = style.colors;
    final colors = [c.lamp, c.heart, c.spruce, c.lavender, c.primary, c.cream];
    final looks = <Object>{};
    final canvas = Canvas(ui.PictureRecorder());
    for (var i = 0; i < 500; i++) {
      final painter = MugPainter(
        style,
        color: colors[i % 6],
        shape: PencilMugShape.values[(i ~/ 6) % 3],
        pattern: PencilMugPattern.values[(i ~/ 18) % 4],
        dieCut: true,
        patternColor: c.lamp,
      );
      looks.add(painter.cacheKey);
      painter.paintImage(canvas, const Size(64, 80), 3);
    }
    expect(looks, hasLength(72));
    expect(PencilImageCache.length, looks.length);
    expect(PencilImageCache.misses, looks.length);
    expect(PencilImageCache.hits, 500 - looks.length);
    expect(
      PencilImageCache.bytes,
      lessThanOrEqualTo(BookTokens.imageCacheBytes),
    );
  });
}
