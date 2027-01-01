import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/photo_decode.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/widgets/picture_rings.dart';

import '../../helpers/fake_catalog.dart';

/// What happened to the pictures of one test.
class _Log {
  /// How long a readback takes; null: until [release].
  Duration? takes = const Duration(milliseconds: 20);
  late final Completer<void> release = Completer();
  bool Function() scrolling = () => false;

  /// How long a decode takes; null: ready at once.
  Duration? decodeTakes;

  /// Pictures that cannot be decoded.
  final Set<int> spoilt = {};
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
    final info = ImageInfo(image: _Pixels(log, id));
    final takes = log.decodeTakes;
    return OneFrameImageStreamCompleter(
      log.spoilt.contains(id)
          ? Future.error(StateError('no picture'))
          : takes == null
          ? SynchronousFuture(info)
          : Future.delayed(takes, () => info),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _Picture && identical(other.log, log) && other.id == id;

  @override
  int get hashCode => Object.hash(identityHashCode(log), id);
}

/// The same as bytes the phone can decode too.
class _Bytes extends MemoryImage {
  _Bytes(this.log) : super(Uint8List(3));

  final _Log log;

  @override
  ImageStreamCompleter loadImage(MemoryImage key, ImageDecoderCallback decode) {
    log.decoded.add(0);
    return OneFrameImageStreamCompleter(
      SynchronousFuture(ImageInfo(image: _Pixels(log, 0))),
    );
  }
}

void main() {
  late _Log log;

  setUp(() {
    log = _Log();
    // A picture an earlier test left loading would keep the queue waiting.
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  });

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

  /// [home] in an app that watches its lists, as the real one does.
  Widget app(Widget home) => MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => OutlineScrollWatch(child: child!),
    home: home,
  );

  /// A list of [rows] with no mug in it.
  Widget plain({Key? key, int rows = 400}) => ListView.builder(
    key: key,
    itemCount: rows,
    itemBuilder: (context, i) => SizedBox(height: 60, child: Text('row $i')),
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

  /// Drags [list] up and down for [time]; no readback may start meanwhile.
  Future<void> dragWithoutReads(
    WidgetTester tester,
    Finder list,
    Duration time,
  ) async {
    final before = log.read.length;
    final finger = await tester.startGesture(tester.getCenter(list));
    await finger.moveBy(const Offset(0, -30));
    for (var ms = 0; ms < time.inMilliseconds; ms += 16) {
      await finger.moveBy(Offset(0, ms ~/ 320 % 2 == 0 ? -5 : 5));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(log.read.length, before, reason: 'read during a scroll');
    await finger.up();
  }

  Future<ScrollableState> pumpList(WidgetTester tester) async {
    await tester.pumpWidget(
      app(
        ListView.builder(itemCount: 400, itemBuilder: (context, i) => mug(i)),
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

  testWidgets('no readback for a hidden page while the shown one scrolls', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        Stack(
          children: [
            Offstage(
              child: TickerMode(
                enabled: false,
                child: ListView(children: [for (var i = 0; i < 5; i++) mug(i)]),
              ),
            ),
            plain(key: const Key('shown')),
          ],
        ),
      ),
    );
    await dragWithoutReads(
      tester,
      find.byKey(const Key('shown')),
      const Duration(seconds: 4),
    );
    await wait(tester, const Duration(seconds: 2));
    expect(log.read, [0, 1, 2, 3, 4]);
  });

  testWidgets('the same for the pages Home builds before they are shown', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        BookTurnSwitcher(
          index: 0,
          count: 2,
          builder: (context, i) => i == 0
              ? plain(key: const Key('shown'))
              : ListView(children: [for (var i = 0; i < 5; i++) mug(i)]),
        ),
      ),
    );
    // Until the other page is built.
    for (var i = 0; i < 100; i++) {
      if (find
          .byType(PictureRingsBuilder, skipOffstage: false)
          .evaluate()
          .isNotEmpty) {
        break;
      }
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(
      find.byType(PictureRingsBuilder, skipOffstage: false),
      findsNWidgets(5),
    );
    await dragWithoutReads(
      tester,
      find.byKey(const Key('shown')),
      const Duration(seconds: 4),
    );
    await wait(tester, const Duration(seconds: 2));
    expect(log.read, [0, 1, 2, 3, 4]);
  });

  testWidgets('in the app a page, a dialog and a sheet that scroll count', (
    tester,
  ) async {
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(
          catalog: Catalog.fromJson({'version': 1, 'mugs': <Object>[]}),
        ),
        collection: fakeCollection(),
      ),
    );
    await wait(tester, const Duration(seconds: 2));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    var next = 0;
    // Mugs that wait below the list, outside it.
    Widget body() => Material(
      child: Column(
        children: [
          Expanded(child: plain(key: const Key('shown'))),
          mug(next++),
        ],
      ),
    );
    for (final open in <void Function()>[
      () => navigator.push(MaterialPageRoute<void>(builder: (_) => body())),
      () => showDialog<void>(
        context: navigator.context,
        builder: (_) => Dialog(child: body()),
      ),
      () => showModalBottomSheet<void>(
        context: navigator.context,
        builder: (_) => body(),
      ),
    ]) {
      // The read waits for the end of the way in, and then for the drag.
      open();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await dragWithoutReads(
        tester,
        find.byKey(const Key('shown')),
        const Duration(seconds: 2),
      );
      final before = log.read.length;
      await wait(tester, const Duration(seconds: 2));
      expect(log.read.length, greaterThan(before));
      navigator.pop();
      await wait(tester, const Duration(seconds: 1));
    }
  });

  /// Flings the list 'shown' and does [stop] while it runs. The outline of
  /// mug 0 must still come: no scroll is left over.
  Future<void> flingAnd(
    WidgetTester tester,
    Future<void> Function() stop,
  ) async {
    await tester.fling(
      find.byKey(const Key('shown')),
      const Offset(0, -300),
      5000,
    );
    await tester.pump(const Duration(milliseconds: 50));
    await stop();
    await wait(tester, const Duration(seconds: 1));
    expect(log.read, [0]);
  }

  testWidgets('a list that goes away in a fling holds nothing up', (
    tester,
  ) async {
    Widget home(bool list) => app(
      Column(
        children: [
          mug(0),
          if (list) Expanded(child: plain(key: const Key('shown'))),
        ],
      ),
    );
    await tester.pumpWidget(home(true));
    await flingAnd(tester, () => tester.pumpWidget(home(false)));
  });

  testWidgets('a list that is hidden in a fling holds nothing up', (
    tester,
  ) async {
    Widget home(bool shown) => app(
      Column(
        children: [
          mug(0),
          Expanded(
            child: Offstage(
              offstage: !shown,
              child: TickerMode(
                enabled: shown,
                child: plain(key: const Key('shown')),
              ),
            ),
          ),
        ],
      ),
    );
    await tester.pumpWidget(home(true));
    await flingAnd(tester, () => tester.pumpWidget(home(false)));
    final list = tester.state<ScrollableState>(
      find.byType(Scrollable, skipOffstage: false),
    );
    expect(list.position.isScrollingNotifier.value, isTrue);
  });

  testWidgets('a page closed in a fling holds nothing up', (tester) async {
    await tester.pumpWidget(app(mug(0)));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => Material(child: plain(key: const Key('shown'))),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await flingAnd(tester, () async => navigator.pop());
  });

  testWidgets('a list inside a list: the inner one counts, and lets go', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        Column(
          children: [
            mug(0),
            Expanded(
              child: ListView(
                children: [
                  SizedBox(height: 300, child: plain(key: const Key('shown'))),
                  const SizedBox(height: 2000),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    await dragWithoutReads(
      tester,
      find.byKey(const Key('shown')),
      const Duration(seconds: 2),
    );
    await wait(tester, const Duration(seconds: 2));
    expect(log.read, [0]);
  });

  testWidgets('a scroll that starts during a decode puts the readback off', (
    tester,
  ) async {
    log.decodeTakes = const Duration(milliseconds: 300);
    await tester.pumpWidget(
      app(
        Column(
          children: [
            // Never at rest: the read starts anyway.
            const CircularProgressIndicator(),
            mug(0),
            Expanded(child: plain(key: const Key('shown'))),
          ],
        ),
      ),
    );
    while (log.decoded.isEmpty) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(log.read, isEmpty);
    await dragWithoutReads(
      tester,
      find.byKey(const Key('shown')),
      const Duration(seconds: 2),
    );
    await wait(tester, const Duration(seconds: 3));
    expect(log.read, [0]);
    expect(log.decoded, [0]);
  });

  testWidgets('a picture that cannot be decoded lets the next one run', (
    tester,
  ) async {
    log.spoilt.add(0);
    await tester.pumpWidget(page([mug(0), mug(1)]));
    await wait(tester, const Duration(seconds: 1));
    expect(find.text('0 failed'), findsOneWidget);
    expect(find.text('1 yes'), findsOneWidget);
    expect(log.read, [1]);
  });

  testWidgets('nothing runs in the background, and it goes on after', (
    tester,
  ) async {
    void go(List<AppLifecycleState> states) =>
        states.forEach(tester.binding.handleAppLifecycleStateChanged);
    addTearDown(tester.binding.resetInternalState);
    final timers = <Timer>[];
    await runZoned(
      () => tester.pumpWidget(page([mug(0), mug(1)])),
      zoneSpecification: ZoneSpecification(
        createPeriodicTimer: (self, parent, zone, period, tick) {
          final timer = parent.createPeriodicTimer(zone, period, tick);
          timers.add(timer);
          return timer;
        },
      ),
    );
    expect(timers.single.isActive, isTrue);
    go([
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    await tester.binding.delayed(const Duration(minutes: 5));
    expect(timers.single.tick, lessThanOrEqualTo(1));
    expect(timers.single.isActive, isFalse);
    expect(log.read, isEmpty);
    go([
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    await wait(tester, const Duration(seconds: 1));
    expect(find.textContaining('yes'), findsNWidgets(2));
  });

  testWidgets('a long row of reads shows what it has found on the way', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        SingleChildScrollView(
          child: Column(children: [for (var i = 0; i < 100; i++) mug(i)]),
        ),
      ),
    );
    await wait(tester, const Duration(milliseconds: 1200));
    expect(log.read.length, lessThan(100));
    expect(find.textContaining('yes'), findsWidgets);
    // The read under way ends before the test does.
    await tester.pumpWidget(const SizedBox());
    await wait(tester, const Duration(milliseconds: 100));
  });

  group('on Android the phone decodes the picture', () {
    const channel = MethodChannel('no.slob.mukihylly/picture_decoder');
    final calls = <MethodCall>[];

    void answer(Object? Function() by) => TestDefaultBinaryMessengerBinding
        .instance
        .defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return by();
        });

    setUp(() {
      calls.clear();
      nativeDecoding = true;
    });
    tearDown(() {
      nativeDecoding = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    Future<String> shown(WidgetTester tester) async {
      await tester.pumpWidget(
        PictureRingsBuilder(
          image: _Bytes(log),
          builder: (context, rings, {required failed}) => Text(
            failed ? 'failed' : 'rings ${rings?.length}',
            textDirection: TextDirection.ltr,
          ),
        ),
      );
      await wait(tester, const Duration(seconds: 1));
      return tester.widget<Text>(find.byType(Text)).data!;
    }

    testWidgets('and nothing is read back from the graphics chip', (
      tester,
    ) async {
      final pixels = Uint8List(8 * 8 * 4);
      for (var y = 2; y < 6; y++) {
        for (var x = 2; x < 6; x++) {
          pixels[(y * 8 + x) * 4 + 3] = 255;
        }
      }
      answer(() => {'rgba': pixels, 'width': 8, 'height': 8});
      expect(await shown(tester), 'rings 1');
      expect(calls.single.method, 'rgba');
      expect(calls.single.arguments, {'bytes': Uint8List(3), 'maxSide': 128});
      expect(log.decoded, isEmpty);
      expect(log.read, isEmpty);
    });

    testWidgets('a picture it cannot decode has failed', (tester) async {
      answer(() => throw PlatformException(code: 'failed'));
      expect(await shown(tester), 'failed');
      expect(log.read, isEmpty);
    });

    testWidgets('before Android 9 the engine still does it', (tester) async {
      answer(() => null);
      expect(await shown(tester), 'rings 1');
      expect(log.read, [0]);
    });
  });
}
