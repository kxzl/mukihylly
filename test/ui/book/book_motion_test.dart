import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';

import '../../helpers/bundled_fonts.dart';
import '../motion/motion_test_utils.dart';

const _items = [
  BookTabItem(PencilGlyph.mug, 'Shelf', PencilTint.lamp),
  BookTabItem(PencilGlyph.wishlistOutline, 'Not yet owned', PencilTint.heart),
  BookTabItem(PencilGlyph.overview, 'Overview', PencilTint.spruce),
];

/// Home-like: three pages, each with [rows] standing rows of a 40 dp piece
/// and a printed line.
class _Home extends StatefulWidget {
  const _Home();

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
          itemCount: _Home.rows,
          itemBuilder: (context, row) => Column(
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

Future<void> _pumpHome(WidgetTester tester, {bool reduced = false}) async {
  tester.view.physicalSize = const Size(411, 914);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(motionApp(home: const _Home(), reduced: reduced));
  await tester.pumpAndSettle();
}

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

  testWidgets('a change moves only pieces on screen, at most 16, and folds '
      'the old page', (tester) async {
    await _pumpHome(tester);
    await tester.tap(find.text('Not yet owned'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    // Fold phase: pieces of page 0 tip back.
    final folding = _moving(tester);
    expect(folding, isNotEmpty);
    await tester.pump(const Duration(milliseconds: 300));
    // Stand phase (360 ms): pieces of page 1 rise; never more than the cap,
    // the wall counted.
    final standing = _moving(tester);
    expect(standing, isNotEmpty);
    // Grouped by the stand value that drives them: the rising page's group
    // holds at most the cap (plus its wall); the old page lies flat.
    final groups = <Animation<double>, int>{};
    for (final box in standing) {
      groups[box.animation] = (groups[box.animation] ?? 0) + 1;
    }
    for (final count in groups.values) {
      expect(count, lessThanOrEqualTo(BookTokens.maxMovingPieces + 1));
    }
    // Rows far below the screen are built in the cache extent but stand.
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
    expect(find.text('Back'), findsNothing, reason: 'the dog-ear has no text');
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    expect(find.text('pushed body'), findsNothing);
    expect(_moving(tester), isEmpty);
    for (final box in poseBoxes(tester)) {
      expect(box.mode, MotionPoseMode.rest);
    }
  });

  testWidgets('the tapped tab springs up, the others drop back', (
    tester,
  ) async {
    await _pumpHome(tester);
    double lift(String label) =>
        tester.getTopLeft(find.text(label).hitTestable()).dy;
    final before = lift('Not yet owned');
    await tester.tap(find.text('Not yet owned'));
    await tester.pumpAndSettle();
    expect(lift('Not yet owned'), closeTo(before - BookTokens.tabSpring, 0.5));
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
    await tester.pump(const Duration(milliseconds: 520));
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

  test('the image tier stays under its byte cap with 500 mugs', () {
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
    // Shared by kind and size: 500 mugs of 6 kinds are 6 images.
    PencilImageCache.clear();
    for (var i = 0; i < 500; i++) {
      PencilImageCache.get(('mug', i % 6), const Size(64, 80), 3, draw);
    }
    expect(PencilImageCache.length, 6);
    expect(PencilImageCache.hits, 494);
  });
}
