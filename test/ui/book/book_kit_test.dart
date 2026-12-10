import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/motion/motion.dart';

import '../../helpers/bundled_fonts.dart';
import '../motion/motion_test_utils.dart';
import '../perf/first_frame_test.dart' show layerMakers;

const _tabs = [
  BookTabItem(PencilGlyph.mug, 'Shelf', PencilTint.lamp),
  BookTabItem(PencilGlyph.wishlistOutline, 'Not yet owned', PencilTint.heart),
  BookTabItem(PencilGlyph.overview, 'Overview', PencilTint.spruce),
];

/// A page like Home's: header with a ribbon, tabs, a standing piece and a
/// list of 40 printed rows.
Widget _page(
  int i, {
  ValueChanged<int>? onTab,
  int selected = 0,
  VoidCallback? onPiece,
}) => BookPage(
  pageKey: 'page-$i',
  crease: i == 0 ? BookCrease.tall : BookCrease.short,
  header: BookHeader(
    title: 'Title$i',
    ribbon: RibbonBookmark(label: 'Settings', onPressed: () {}),
  ),
  tabs: BookTabs(selected: selected, onSelected: onTab ?? (_) {}, items: _tabs),
  slivers: [
    SliverToBoxAdapter(
      child: StandUp(
        depth: BookDepth.floor,
        child: GestureDetector(
          onTap: onPiece,
          child: SizedBox(
            key: ValueKey('piece-$i'),
            height: 60,
            child: const ColoredBox(color: Color(0xFF884422)),
          ),
        ),
      ),
    ),
    SliverList.builder(
      itemCount: 40,
      itemBuilder: (context, row) =>
          SizedBox(height: 48, child: Text('Row $row of page $i')),
    ),
  ],
);

class _Switcher extends StatefulWidget {
  const _Switcher();

  @override
  State<_Switcher> createState() => _SwitcherState();
}

class _SwitcherState extends State<_Switcher> {
  int index = 0;

  @override
  Widget build(BuildContext context) => BookTurnSwitcher(
    index: index,
    count: 3,
    builder: (context, i) =>
        _page(i, selected: index, onTab: (t) => setState(() => index = t)),
  );
}

void main() {
  setUpAll(loadBundledFonts);
  tearDown(BookPreview.reset);

  group('poses', () {
    test('StandUpPose is the identity standing and keeps the hinge', () {
      const pose = StandUpPose();
      const size = Size(120, 80);
      expect(pose.writeTransform(Matrix4.identity(), 1, size), isFalse);
      final m = Matrix4.identity();
      expect(pose.writeTransform(m, 0, size), isTrue);
      final hinge = MatrixUtils.transformPoint(m, const Offset(60, 80));
      expect(hinge.dx, closeTo(60, 1e-6));
      expect(hinge.dy, closeTo(80, 1e-6));
      // Lying flat, the top comes down towards the hinge.
      final top = MatrixUtils.transformPoint(m, const Offset(60, 0));
      expect(top.dy, greaterThan(60));
      expect(pose.opacityAt(0), 1);
    });

    test('LeafPose lies flat at 0 and hides past 90 degrees', () {
      const leaf = LeafPose();
      expect(
        leaf.writeTransform(Matrix4.identity(), 0, const Size(400, 800)),
        isFalse,
      );
      expect(leaf.opacityAt(0), 1);
      expect(leaf.opacityAt(1), 0);
      const back = LeafPose(reverse: true);
      expect(
        back.writeTransform(Matrix4.identity(), 1, const Size(400, 800)),
        isFalse,
      );
      expect(back.opacityAt(0), 0);
    });
  });

  test(
    'the stand-up stagger ends by the end of the phase for 1 to 30 pieces',
    () {
      for (var n = 1; n <= 30; n++) {
        for (var i = 0; i < n; i++) {
          final w = BookMotion.standInterval(i, n);
          expect(w.begin, greaterThanOrEqualTo(0));
          expect(w.end, lessThanOrEqualTo(1));
          expect(w.end - w.begin, greaterThan(0.7), reason: 'piece $i of $n');
        }
      }
      expect(BookMotion.gagEnd, BookMotion.total);
      expect(BookMotion.total, lessThan(600));
    },
  );

  test('a gag is never picked on a cold start or in a widget test', () {
    const spots = [BookGagSpot('a'), BookGagSpot('b')];
    expect(BookGag.pick('shelf', 0, spots), isNull);
    expect(BookGag.pick('shelf', 5, spots), isNull);
    BookGag.enabled = true;
    addTearDown(() => BookGag.enabled = null);
    final picked = [
      for (var t = 1; t <= 300; t++) BookGag.pick('shelf', t, spots),
    ];
    final some = picked.whereType<BookGagSpot>().length;
    expect(some, inInclusiveRange(60, 140), reason: 'about 1 in 3');
    expect(BookGag.pick('shelf', 7, spots), BookGag.pick('shelf', 7, spots));
  });

  for (final (size, scale) in [
    (const Size(360, 800), 1.0),
    (const Size(360, 800), 2.0),
    (const Size(411, 914), 1.0),
  ]) {
    testWidgets('a page lays out at $size, text scale $scale', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        motionApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(scale),
            ),
            child: _page(0),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Title0'), findsOneWidget);
      expect(find.text('Not yet owned'), findsOneWidget);
      final context = tester.element(find.text('Row 0 of page 0'));
      expect(BookTabs.insetOf(context), greaterThanOrEqualTo(48));
      for (final (name, finder) in layerMakers) {
        expect(finder, findsNothing, reason: name);
      }
      // The floor's first row starts below the crease (above it at 2.0,
      // where the crease is the header band).
      final row = tester.getTopLeft(find.text('Row 0 of page 0')).dy;
      if (scale < BookTokens.largeTextScale) {
        expect(row, greaterThan(size.height * BookTokens.creaseTall));
      } else {
        expect(row, lessThan(size.height * BookTokens.creaseTall));
      }
    });
  }

  testWidgets('a piece lying flat takes the tap at its standing rect', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      motionApp(
        home: BookStandUpScope(
          stand: const AlwaysStoppedAnimation(0),
          child: Center(
            child: StandUp(
              depth: BookDepth.floor,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                child: const SizedBox(
                  key: ValueKey('flat'),
                  width: 100,
                  height: 100,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final box = poseBoxes(tester).single;
    expect(box.mode, MotionPoseMode.play);
    // The top of its resting rect: lying flat, nothing is drawn there.
    // The resting rect is centred on the 800 x 600 test screen.
    await tester.tapAt(const Offset(400, 255));
    expect(taps, 1);
  });

  testWidgets('a tab tap during a change jumps it to the end and lands', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(411, 914);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(motionApp(home: const _Switcher()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not yet owned'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    // Mid change: the new page already takes taps.
    expect(find.text('Row 0 of page 1'), findsOneWidget);
    await tester.tap(find.text('Overview').hitTestable());
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Row 0 of page 2'), findsOneWidget);
    expect(find.text('Row 0 of page 1'), findsNothing);
    // At rest: no pose box plays, nothing is snapshotted.
    for (final box in poseBoxes(tester)) {
      expect(box.mode, MotionPoseMode.rest);
    }
    // Back to page 0: its state was kept (still built, offstage).
    await tester.tap(find.text('Shelf').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Row 0 of page 0'), findsOneWidget);
  });

  testWidgets('the pages not shown yet are built offstage, one per idle '
      'slot, with their tickers off (art pass F2)', (tester) async {
    tester.view.physicalSize = const Size(411, 914);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(motionApp(home: const _Switcher()));
    await tester.pumpAndSettle();
    Finder row(int page) =>
        find.text('Row 0 of page $page', skipOffstage: false);
    expect(row(1), findsNothing, reason: 'not in the first frames');
    expect(row(2), findsNothing);

    await tester.pump(const Duration(milliseconds: BookMotion.warmIdle));
    await tester.pump();
    expect(row(1), findsOneWidget);
    expect(row(2), findsNothing, reason: 'one page per idle slot');
    expect(find.text('Row 0 of page 1'), findsNothing, reason: 'offstage');
    expect(TickerMode.valuesOf(tester.element(row(1))).enabled, isFalse);

    await tester.pump(const Duration(milliseconds: BookMotion.warmIdle));
    await tester.pump();
    expect(row(2), findsOneWidget);
    expect(TickerMode.valuesOf(tester.element(row(2))).enabled, isFalse);

    // A first visit now builds no page for the first time.
    List<State> pages() =>
        tester.stateList(find.byType(BookPage, skipOffstage: false)).toList();
    final before = pages();
    await tester.tap(find.text('Overview'));
    await tester.pump();
    expect(pages(), before, reason: 'no page built on the tap');
    await tester.pumpAndSettle();
    expect(find.text('Row 0 of page 2'), findsOneWidget);
  });

  testWidgets('a change starts its clock after the frame that lays out the '
      'new page, so a slow first frame does not eat the turn (art pass F2)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(411, 914);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(motionApp(home: const _Switcher()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not yet owned'));
    // The frame of the tap builds page 1 for the first time; the next frame
    // comes 400 ms later, as after a build that stalls.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final stand = BookPage.of(tester.element(find.text('Row 0 of page 1')))
        .stand;
    expect(stand.value, 0, reason: 'the new page still lies flat');
    final leaf = poseBoxes(tester).where((b) => b.pose is LeafPose).toList();
    expect(leaf, isNotEmpty);
    for (final box in leaf) {
      expect(box.animation.value, 0, reason: 'the leaf has not turned yet');
    }
    // From here the whole change plays: the page is seen standing up.
    var between = false;
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (stand.value > 0.05 && stand.value < 0.95) between = true;
    }
    expect(between, isTrue);
    await tester.pumpAndSettle();
    expect(stand.value, 1);
  });

  testWidgets('reduced motion: the change is a fade with no transform', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(411, 914);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(motionApp(home: const _Switcher(), reduced: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not yet owned'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final playing = poseBoxes(tester)
        .where((b) => b.mode == MotionPoseMode.play)
        .toList();
    expect(playing, isNotEmpty);
    for (final box in playing) {
      expect(box.pose, isA<FadePose>());
    }
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.text('Row 0 of page 1'), findsOneWidget);
  });

  testWidgets('a frozen preview change shows both pages', (tester) async {
    BookPreview.turnFrom = 0;
    BookPreview.turnT = 0.45;
    await tester.pumpWidget(
      motionApp(
        home: BookTurnSwitcher(
          index: 1,
          count: 3,
          builder: (context, i) => _page(i, selected: 1),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Row 0 of page 0'), findsOneWidget);
    expect(find.text('Row 0 of page 1'), findsOneWidget);
    expect(BookPreview.turnFrom, isNull, reason: 'used once');
  });

  test('the book kit makes no shadow, blur or offscreen layer', () {
    final banned = RegExp(
      r'\b(BoxShadow|Opacity\(|ShaderMask|BackdropFilter|ImageFiltered|'
      r'ColorFiltered|MaskFilter|saveLayer|Clip\.antiAlias)',
    );
    for (final file in Directory('lib/ui/book').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trim();
        if (line.startsWith('//')) continue;
        expect(
          banned.hasMatch(line),
          isFalse,
          reason: '${file.path}:${i + 1}: $line',
        );
      }
    }
  });

  testWidgets('a header marked for layout again in the same frame is '
      'measured on the next frame, without an assertion', (tester) async {
    final header = GlobalKey();
    var dirty = false;
    await tester.pumpWidget(
      motionApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            // Runs before the page's own measure (registered in its build,
            // later in this frame): a language change does this.
            if (dirty) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                header.currentContext?.findRenderObject()?.markNeedsLayout();
              });
            }
            return BookPage(
              pageKey: 'measure',
              crease: BookCrease.short,
              header: SizedBox(key: header, height: dirty ? 90 : 60),
              slivers: const [SliverToBoxAdapter(child: Text('body'))],
            );
          },
        ),
      ),
    );
    await tester.pump();
    dirty = true;
    tester.element(find.byType(StatefulBuilder)).markNeedsBuild();
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // The band follows the new header: the body starts below it.
    final band = tester.getBottomLeft(find.byKey(header)).dy;
    expect(tester.getTopLeft(find.text('body')).dy, greaterThan(band));
  });
}
