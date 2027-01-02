import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../data/photo_decode.dart';
import '../../logic/mask_rings.dart';
import '../../logic/rgba_image.dart';
import '../../theme/app_theme.dart';

/// The outline of a cut-out picture, in shares of its square ([maskRings]).
typedef PictureRings = List<List<Offset>>;

/// The outline of the cut-out [image] with the hole in its handle, read from
/// every few pixels.
PictureRings ringsOfPixels(RgbaImage image) {
  const most = _PictureRingsBuilderState._pixels;
  final longest = math.max(image.width, image.height);
  if (longest <= most) {
    return maskRings(image.pixels, image.width, image.height);
  }
  final w = math.max(1, image.width * most ~/ longest);
  final h = math.max(1, image.height * most ~/ longest);
  final small = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      small[(y * w + x) * 4 + 3] = image.alphaAt(
        (x + .5) * image.width ~/ w,
        (y + .5) * image.height ~/ h,
      );
    }
  }
  return maskRings(small, w, h);
}

/// Finds the outline of the cut-out [image] and builds with it: null while it
/// is not known yet, empty for a picture that is opaque to its edges, and
/// `failed` for one that cannot be read.
class PictureRingsBuilder extends StatefulWidget {
  const PictureRingsBuilder({
    super.key,
    required this.image,
    this.large = false,
    this.holes = true,
    required this.builder,
  });

  /// Null for nothing to look for: the outline is empty at once.
  final ImageProvider? image;

  /// For a picture drawn large: the outline is read more finely.
  final bool large;

  /// Also the inside of a mug's handle.
  final bool holes;

  final Widget Function(
    BuildContext context,
    PictureRings? rings, {
    required bool failed,
  })
  builder;

  @override
  State<PictureRingsBuilder> createState() => _PictureRingsBuilderState();
}

class _PictureRingsBuilderState extends State<PictureRingsBuilder> {
  /// The outlines read so far, by picture and size, the one used longest ago
  /// first. A few points each. None of a [MemoryImage]: its key would hold the
  /// whole picture file.
  static final Map<
    (ImageProvider, bool),
    ({PictureRings all, PictureRings outer})
  >
  _known = {};

  /// Keeps [rings] for [key], the last to go.
  static void _keep(
    (ImageProvider, bool) key,
    ({PictureRings all, PictureRings outer}) rings,
  ) {
    if (key.$1 is MemoryImage) return;
    _known[key] = rings;
    if (_known.length > _knownMost) _known.remove(_known.keys.first);
  }

  static const int _knownMost = 300;

  /// The side the picture is decoded at to find its outline.
  static const int _pixels = 128, _pixelsLarge = 192;

  ImageProvider? _source;

  /// The read this widget waits for.
  _OutlineRead? _read;

  static const ({PictureRings all, PictureRings outer}) _none = (
    all: [],
    outer: [],
  );
  ({PictureRings all, PictureRings outer})? _rings = _none;
  bool _failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _look();
  }

  @override
  void didUpdateWidget(PictureRingsBuilder old) {
    super.didUpdateWidget(old);
    if (old.large != widget.large) _source = null;
    _look();
  }

  @override
  void dispose() {
    _OutlineQueue.leave(this);
    super.dispose();
  }

  void _look() {
    final image = widget.image;
    if (image == _source) return;
    _source = image;
    _failed = false;
    _OutlineQueue.leave(this);
    _rings = image == null ? _none : _recall((image, widget.large));
    if (_rings != null) return;
    _OutlineQueue.ask(this, (
      image!,
      widget.large,
    ), createLocalImageConfiguration(context));
  }

  /// The outline kept for [key], now the last to go.
  static ({PictureRings all, PictureRings outer})? _recall(
    (ImageProvider, bool) key,
  ) {
    final rings = _known.remove(key);
    if (rings != null) _known[key] = rings;
    return rings;
  }

  /// The outline is read, or null: the picture cannot be read.
  void _finish(({PictureRings all, PictureRings outer})? found) {
    if (!mounted) return;
    setState(() {
      _rings = found ?? _none;
      _failed = found == null;
    });
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    widget.holes ? _rings?.all : _rings?.outer,
    failed: _failed,
  );
}

/// One outline to read, shared by every widget that shows the picture.
class _OutlineRead {
  _OutlineRead(this.key, this.configuration);

  final (ImageProvider, bool) key;
  final ImageConfiguration configuration;
  final Set<_PictureRingsBuilderState> widgets = {};

  /// Started although the app was not still ([_OutlineQueue]).
  bool forced = false;

  /// Its pixels are being read back: it can no longer be stopped.
  bool reading = false;

  /// Steps of [_OutlineQueue] since it started.
  int steps = 0;

  ({PictureRings all, PictureRings outer})? rings;

  ImageStream? _stream;
  ImageStreamListener? _listener;

  void listen(ImageStream stream, ImageStreamListener listener) {
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  void stopListening() {
    final listener = _listener;
    if (listener != null) _stream?.removeListener(listener);
    _stream = null;
    _listener = null;
  }
}

/// Tells the outline queue which lists below it scroll. The app puts one over
/// its Navigator, so pages, dialogs and sheets are all below it. No listener in
/// the app may stop a [ScrollNotification] on its way up.
class OutlineScrollWatch extends StatelessWidget {
  const OutlineScrollWatch({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: (n) {
          _OutlineQueue.scrolled(n);
          return false;
        },
        child: child,
      );
}

/// Reads outlines one at a time in the whole app, when little else is drawn.
///
/// Why: `Image.toByteData` makes Flutter 3.50 wait for the graphics chip
/// (`vkDeviceWaitIdle`) on one thread while others may hand it work, which
/// Vulkan forbids and which has frozen phones
/// (https://github.com/flutter/flutter/issues/186573). A quick scroll over
/// Overview asked for over a hundred reads between its frames. This makes the
/// overlap rare, not impossible. On Android the phone decodes the picture
/// instead ([pixelsByPhone]), so nothing is read back; before Android 9, where
/// it cannot, Flutter draws without Vulkan. The queue can go once the app is on
/// a Flutter with that fix.
///
/// A read starts when the last [_step] had no frame, none is asked for,
/// nothing ticks, no other picture is loading, and no list scrolls. The next
/// one follows at once if that still holds: outlines found are handed out
/// together, at most about [_hold] steps late, so few frames are drawn in
/// between. On a page that never comes to rest one read starts after every
/// [_patience] busy steps, frames or not.
///
/// No read starts while a list on screen scrolls (one below
/// [OutlineScrollWatch]) or while the app is in the background. A read that
/// has started is not stopped by either. A read that does not end gives up its
/// turn after [_stuck] steps; the next one then runs beside it.
///
/// The decoding for the outline waits its turn too: it gives the chip work,
/// and a mug that has scrolled past needs none.
abstract final class _OutlineQueue {
  static const Duration _step = Duration(milliseconds: 100);

  /// In steps: how long a page may stay busy before a read starts anyway, how
  /// long found outlines wait for the others, and when a read that does not
  /// end gives up its turn.
  static const int _patience = 10, _hold = 5, _stuck = 100;

  static final Map<(ImageProvider, bool), _OutlineRead> _waiting = {};
  static _OutlineRead? _active;

  /// Read, not handed out yet.
  static final List<_OutlineRead> _found = [];

  static Timer? _timer;
  static int _busy = 0;

  /// Steps since the first of [_found].
  static int _held = 0;

  /// Waits for the app to come back, in place of [_timer].
  static AppLifecycleListener? _away;

  /// Lists that said they scroll. Only a hint where to look: [_scrolls] asks
  /// each one, so a list that went away or stopped without a word is no scroll.
  static final Set<ScrollableState> _lists = {};

  /// The last frame seen by a step.
  static Duration? _frame;

  static void ask(
    _PictureRingsBuilderState widget,
    (ImageProvider, bool) key,
    ImageConfiguration configuration,
  ) {
    final active = _active;
    final read = active != null && active.key == key
        ? active
        : _waiting[key] ??= _OutlineRead(key, configuration);
    read.widgets.add(widget);
    widget._read = read;
    _wake();
  }

  static void scrolled(ScrollNotification n) {
    final list = n.context?.findAncestorStateOfType<ScrollableState>();
    if (list == null) return;
    if (n is ScrollEndNotification) {
      _lists.remove(list);
    } else if (_lists.add(list)) {
      _lists.removeWhere((l) => !l.mounted);
    }
  }

  static void _wake() {
    if (_timer != null) return;
    _away?.dispose();
    _away = null;
    _busy = 0;
    _frame = null;
    _timer = Timer.periodic(_step, (_) => _tick());
  }

  /// No steps in the background: nothing may start there.
  static void _sleep() {
    _stopTimer();
    _away = AppLifecycleListener(
      onStateChange: (_) {
        if (SchedulerBinding.instance.framesEnabled) _wake();
      },
    );
  }

  static void _stopTimer() {
    _timer?.cancel();
    _timer = null;
    _away?.dispose();
    _away = null;
  }

  /// [widget] is gone or shows another picture.
  static void leave(_PictureRingsBuilderState widget) {
    final read = widget._read;
    widget._read = null;
    if (read == null) return;
    read.widgets.remove(widget);
    if (read.widgets.isNotEmpty) return;
    if (identical(_waiting[read.key], read)) _waiting.remove(read.key);
    _found.remove(read);
    if (!read.reading) {
      read.stopListening();
      if (identical(_active, read)) _active = null;
    }
    _restIfDone();
  }

  static void _restIfDone() {
    if (_waiting.isNotEmpty ||
        _found.isNotEmpty ||
        (_active?.widgets.isNotEmpty ?? false)) {
      return;
    }
    _stopTimer();
  }

  static bool get _scrolling => _lists.any(_scrolls);

  /// A list on a hidden page can stand still half way through a fling, for as
  /// long as its tickers are off: it draws nothing.
  static bool _scrolls(ScrollableState list) =>
      list.mounted &&
      list.position.isScrollingNotifier.value &&
      TickerMode.getValuesNotifier(list.context).value.enabled;

  static bool get _still {
    final scheduler = SchedulerBinding.instance;
    return scheduler.framesEnabled &&
        scheduler.schedulerPhase == SchedulerPhase.idle &&
        !scheduler.hasScheduledFrame &&
        scheduler.transientCallbackCount == 0 &&
        scheduler.currentSystemFrameTimeStamp == _frame &&
        PaintingBinding.instance.imageCache.pendingImageCount == 0 &&
        !_scrolling;
  }

  static void _tick() {
    if (_found.isNotEmpty && ++_held >= _hold) _handOut();
    if (!SchedulerBinding.instance.framesEnabled) {
      _handOut();
      if (_timer != null) _sleep();
      return;
    }
    final active = _active;
    if (active != null) {
      if (++active.steps < _stuck) return;
      // Its outline still counts if it comes; the others go on.
      _active = null;
    }
    final still = _still;
    _frame = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    if (_waiting.isEmpty) {
      _handOut();
    } else if (still) {
      _start(forced: false);
    } else if (_scrolling) {
      _busy = 0;
      _handOut();
    } else if (++_busy >= _patience) {
      _start(forced: true);
    } else {
      _handOut();
    }
  }

  static void _start({required bool forced}) {
    _busy = 0;
    final read = _waiting.remove(_waiting.keys.first)!
      ..forced = forced
      ..steps = 0;
    _active = read;
    final side = read.key.$2
        ? _PictureRingsBuilderState._pixelsLarge
        : _PictureRingsBuilderState._pixels;
    unawaited(_read(read, side));
  }

  /// Android decodes the picture: the graphics chip has no part in it. Elsewhere
  /// the engine does.
  static Future<void> _read(_OutlineRead read, int side) async {
    read.reading = true;
    PictureRings? found;
    try {
      final pixels = await pixelsByPhone(read.key.$1, maxSide: side);
      if (pixels == null) {
        read.reading = false;
        if (read.widgets.isNotEmpty) return _byEngine(read, side);
      } else {
        found = maskRings(pixels.pixels, pixels.width, pixels.height);
      }
    } catch (_) {
      // A picture that cannot be read: `failed`.
    }
    _end(read, found);
  }

  /// The engine decodes the picture and reads it back from the graphics chip.
  static void _byEngine(_OutlineRead read, int pixels) {
    final image = read.key.$1;
    read.listen(
      ResizeImage(
        image,
        width: pixels,
        height: pixels,
        policy: ResizeImagePolicy.fit,
      ).resolve(read.configuration),
      ImageStreamListener(
        (info, _) => unawaited(_decoded(read, info)),
        onError: (_, _) => _end(read, null),
      ),
    );
  }

  static Future<void> _decoded(_OutlineRead read, ImageInfo info) async {
    if (read.reading) return info.dispose();
    read.stopListening();
    final turn = identical(_active, read);
    final may = read.forced
        ? SchedulerBinding.instance.framesEnabled && !_scrolling
        : _still;
    if (!turn || !may) {
      // The app moved on while the picture was decoded: back to the front.
      info.dispose();
      if (turn) _active = null;
      if (_waiting.containsKey(read.key)) {
        for (final widget in read.widgets) {
          widget._read = _waiting[read.key]!..widgets.add(widget);
        }
        return;
      }
      final others = Map.of(_waiting);
      _waiting
        ..clear()
        ..[read.key] = read
        ..addAll(others);
      _wake();
      return;
    }
    read.reading = true;
    PictureRings? found;
    try {
      final image = info.image;
      final int width = image.width, height = image.height;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data != null) {
        found = maskRings(data.buffer.asUint8List(), width, height);
      }
    } catch (_) {
      // A picture that cannot be read: `failed`.
    } finally {
      info.dispose();
    }
    _end(read, found);
  }

  static void _end(_OutlineRead read, PictureRings? found) {
    read.stopListening();
    if (found != null) {
      final rings = read.rings = (all: found, outer: outerRings(found));
      _PictureRingsBuilderState._keep(read.key, rings);
    }
    if (read.widgets.isNotEmpty) _found.add(read);
    // A read that had given up its turn starts no other.
    final turn = identical(_active, read);
    if (turn) _active = null;
    if (turn && _waiting.isNotEmpty && _still) {
      _start(forced: false);
    } else {
      _handOut();
    }
  }

  static void _handOut() {
    final found = List.of(_found);
    _found.clear();
    _held = 0;
    for (final read in found) {
      for (final widget in List.of(read.widgets)) {
        widget
          .._read = null
          .._finish(read.rings);
      }
    }
    _restIfDone();
  }
}

/// The firm line of the Clear look round the cut-out [image], over it in the
/// same square of [side]: white china shows on white paper and a black mug on
/// black. Nothing for a picture with no edge of its own.
class PictureEdge extends StatelessWidget {
  const PictureEdge({
    super.key,
    required this.image,
    required this.side,
    required this.child,
  });

  final ImageProvider image;
  final double side;

  /// The picture.
  final Widget child;

  @override
  Widget build(BuildContext context) => PictureRingsBuilder(
    image: image,
    large: side >= PictureEdgePainter.large,
    builder: (context, rings, {required failed}) => CustomPaint(
      foregroundPainter: PictureEdgePainter(
        rings ?? const [],
        context.pencil.colors.ink,
      ),
      child: child,
    ),
  );
}

/// A whole line along [rings], over the picture they were read from. The box is
/// the picture's own, or a square with the picture in the middle.
class PictureEdgePainter extends CustomPainter {
  const PictureEdgePainter(this.rings, this.color);

  /// From this side on the line is a little thicker.
  static const double large = 120;

  final PictureRings rings;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.longestSide;
    final origin = Offset(size.width - side, size.height - side) / 2;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = side >= large ? 3 : 2.2
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    for (final ring in rings) {
      canvas.drawPath(
        Path()..addPolygon([for (final p in ring) origin + p * side], true),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(PictureEdgePainter old) =>
      old.color != color || !sameRings(old.rings, rings);
}

/// Whether [a] and [b] are the same lines.
bool sameRings(PictureRings a, PictureRings b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].length != b[i].length || a[i].first != b[i].first) return false;
  }
  return true;
}
