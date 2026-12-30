import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/ui/widgets/picture_rings.dart';

/// What happened to the pictures of one test.
class _Log {
  /// How long a readback takes; null: until [release].
  Duration? takes = const Duration(milliseconds: 20);
  late final Completer<void> release = Completer();
  bool Function() scrolling = () => false;
  final Set<int> broken = {};

  final List<int> decoded = [];
  final List<int> read = [];
  int inFlight = 0, most = 0, whileScrolling = 0;
  int opened = 0, disposed = 0;
}

/// An 8 px picture, opaque in the middle, that counts its readbacks.
class _Pixels implements ui.Image {
  _Pixels(this.log, this.id, {this.copy = false}) {
    if (copy) log.opened++;
  }

  /// Handed to a listener, who must dispose it. The first one is the image
  /// cache's own.
  final bool copy;

  final _Log log;
  final int id;

  @override
  int get width => 8;

  @override
  int get height => 8;

  @override
  ui.Image clone() => _Pixels(log, id, copy: true);

  @override
  bool isCloneOf(ui.Image other) => other is _Pixels && other.id == id;

  @override
  void dispose() {
    if (copy) log.disposed++;
  }

  @override
  Future<ByteData?> toByteData({
    ui.ImageByteFormat format = ui.ImageByteFormat.rawRgba,
  }) async {
    log.read.add(id);
    if (log.scrolling()) log.whileScrolling++;
    log.inFlight++;
    if (log.inFlight > log.most) log.most = log.inFlight;
    final takes = log.takes;
    takes == null
        ? await log.release.future
        : await Future<void>.delayed(takes);
    log.inFlight--;
    if (log.broken.contains(id)) throw StateError('no pixels');
    final data = ByteData(8 * 8 * 4);
    for (var y = 2; y < 6; y++) {
      for (var x = 2; x < 6; x++) {
        data.setUint8((y * 8 + x) * 4 + 3, 255);
      }
    }
    return data;
  }

  @override
  List<StackTrace>? debugGetOpenHandleStackTraces() => null;

  @override
  bool get debugDisposed => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

@immutable
class _Picture extends ImageProvider<_Picture> {
  const _Picture(this.log, this.id);

  final _Log log;
  final int id;

  @override
  Future<_Picture> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Picture key, ImageDecoderCallback decode) {
    log.decoded.add(id);
    return OneFrameImageStreamCompleter(
      SynchronousFuture(ImageInfo(image: _Pixels(log, id))),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _Picture && identical(other.log, log) && other.id == id;

  @override
  int get hashCode => Object.hash(identityHashCode(log), id);
}

void main() {
  late _Log log;

  setUp(() => log = _Log());

  /// Picture [id] with `none`, `yes` or `failed` for its outline.
  Widget mug(int id, {Key? key}) => PictureRingsBuilder(
    key: key,
    image: _Picture(log, id),
    builder: (context, rings, {required failed}) => SizedBox(
      height: 100,
      child: Text(
        '$id ${failed
            ? 'failed'
            : rings == null
            ? 'none'
            : 'yes'}',
        textDirection: TextDirection.ltr,
      ),
    ),
  );

  Widget page(List<Widget> children) => Directionality(
    textDirection: TextDirection.ltr,
    child: Column(children: children),
  );

  /// Lets [time] pass with a frame every 16 ms only where one is asked for.
  Future<void> wait(WidgetTester tester, Duration time) async {
    for (var ms = 0; ms < time.inMilliseconds; ms += 16) {
      if (tester.binding.hasScheduledFrame) {
        await tester.pump(const Duration(milliseconds: 16));
      } else {
        await tester.binding.delayed(const Duration(milliseconds: 16));
      }
    }
    await tester.pump();
  }

  Future<ScrollableState> pumpList(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ListView.builder(
          itemCount: 400,
          itemBuilder: (context, i) => mug(i),
        ),
      ),
    );
    final list = tester.state<ScrollableState>(find.byType(Scrollable).first);
    log.scrolling = () => list.position.isScrollingNotifier.value;
    return list;
  }

  testWidgets('a fling over many mugs has one readback at a time', (
    tester,
  ) async {
    await pumpList(tester);
    await tester.fling(find.byType(ListView), const Offset(0, -500), 6000);
    await wait(tester, const Duration(seconds: 6));
    expect(log.read, isNotEmpty);
    expect(log.most, 1);
  });

  testWidgets('no readback starts during a scroll', (tester) async {
    final list = await pumpList(tester);
    await tester.fling(find.byType(ListView), const Offset(0, -500), 6000);
    await tester.pump(const Duration(milliseconds: 16));
    expect(log.scrolling(), isTrue);
    await wait(tester, const Duration(seconds: 6));
    expect(log.scrolling(), isFalse);
    expect(list.position.pixels, greaterThan(1500));
    expect(log.whileScrolling, 0);
  });

  testWidgets('when the scroll ends every outline in sight arrives', (
    tester,
  ) async {
    await pumpList(tester);
    await tester.fling(find.byType(ListView), const Offset(0, -500), 6000);
    await wait(tester, const Duration(seconds: 6));
    expect(find.textContaining('yes'), findsAtLeastNWidgets(6));
    expect(find.textContaining('none'), findsNothing);
    // The mugs that went by were neither read nor decoded.
    expect(log.read.length, lessThan(30));
    expect(log.decoded.length, log.read.length);
  });

  testWidgets('outlines found together are shown together', (tester) async {
    await tester.pumpWidget(page([for (var i = 0; i < 5; i++) mug(i)]));
    while (log.read.length < 5) {
      expect(find.textContaining('yes'), findsNothing);
      await tester.binding.delayed(const Duration(milliseconds: 10));
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
    await wait(tester, const Duration(milliseconds: 100));
    expect(find.textContaining('yes'), findsNWidgets(5));
  });

  testWidgets('a widget that is gone or changed does no readback', (
    tester,
  ) async {
    await tester.pumpWidget(page([mug(0, key: const Key('a')), mug(1)]));
    await tester.pumpWidget(page([mug(2, key: const Key('a'))]));
    await wait(tester, const Duration(seconds: 1));
    expect(log.read, [2]);
    expect(log.decoded, [2]);
    expect(find.text('2 yes'), findsOneWidget);
  });

  testWidgets('one picture shown twice is read once', (tester) async {
    await tester.pumpWidget(page([mug(0), mug(0), mug(1)]));
    await wait(tester, const Duration(seconds: 1));
    expect(log.read, [0, 1]);
    expect(find.text('0 yes'), findsNWidgets(2));
  });

  testWidgets('a readback that fails lets the next one run', (tester) async {
    log.broken.add(0);
    await tester.pumpWidget(page([mug(0), mug(1)]));
    await wait(tester, const Duration(seconds: 1));
    expect(find.text('0 failed'), findsOneWidget);
    expect(find.text('1 yes'), findsOneWidget);
  });

  testWidgets('a readback that does not end gives up its turn', (tester) async {
    log.takes = null;
    await tester.pumpWidget(page([mug(0), mug(1)]));
    await wait(tester, const Duration(seconds: 1));
    expect(log.read, [0]);
    log.takes = const Duration(milliseconds: 20);
    await wait(tester, const Duration(seconds: 11));
    expect(find.text('0 none'), findsOneWidget);
    expect(find.text('1 yes'), findsOneWidget);
    // It still counts when it comes.
    log.release.complete();
    await wait(tester, const Duration(milliseconds: 100));
    expect(find.text('0 yes'), findsOneWidget);
  });

  testWidgets('a page that never rests still gets its outlines, slowly', (
    tester,
  ) async {
    await tester.pumpWidget(
      page([
        const CircularProgressIndicator(),
        for (var i = 0; i < 3; i++) mug(i),
      ]),
    );
    await wait(tester, const Duration(milliseconds: 900));
    expect(log.read, isEmpty);
    await wait(tester, const Duration(seconds: 4));
    expect(find.textContaining('yes'), findsNWidgets(3));
    expect(log.most, 1);
  });

  testWidgets('every picture opened is let go', (tester) async {
    log.broken.add(1);
    await tester.pumpWidget(page([for (var i = 0; i < 4; i++) mug(i)]));
    await wait(tester, const Duration(milliseconds: 130));
    await tester.pumpWidget(page([mug(3)]));
    await wait(tester, const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox());
    expect(log.opened, greaterThan(0));
    expect(log.disposed, log.opened);
  });
}
