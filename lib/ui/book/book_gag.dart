import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import '../motion/motion_pose.dart';
import '../motion/motion_pose_box.dart';
import '../pencil/pencil.dart';
import 'book_page.dart';

/// A place on a page where a critter may land (owner decision D8): the
/// shelf's first step end, a mug handle. The page lists its spots in
/// `BookPage.gagSpots`; a [BookGag] at that place shows its critter when the
/// page's seed picks the spot.
@immutable
class BookGagSpot {
  const BookGagSpot(this.id, {this.sleepy = false});

  /// Stable within the page.
  final String id;

  /// True for a spot of the sleeping cat: late at night it is the one a page
  /// picks, every time ([BookGag.lateNight]).
  final bool sleepy;

  @override
  bool operator ==(Object other) => other is BookGagSpot && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'BookGagSpot($id)';
}

/// A critter that may pop in late on a page change: shows [child] when the
/// page's gag seed picks [spot], else nothing. About one page change in
/// `BookTokens.gagRatio` gets one gag (`pencilHash(pageKey, turnCount) % 3 ==
/// 0`), never on the first frame of a cold start, never in widget tests
/// unless a test sets [enabled]. A2 plays the pop and hop
/// (`BookMotion.gagStart` to `gagEnd`); A1 shows the critter still.
class BookGag extends StatelessWidget {
  const BookGag({
    super.key,
    required this.spot,
    required this.child,
    this.interactive = false,
    this.pose = const GagPose(),
  });

  final BookGagSpot spot;

  /// The critter (`PencilCritter` from the kit). Hidden from screen readers
  /// and deaf to taps, unless it is [interactive].
  final Widget child;

  /// True for a critter that answers a tap and speaks to a screen reader
  /// itself (`PetCritter`).
  final bool interactive;

  /// How the critter comes in: it pops up from its base by default (the fox
  /// rises from behind an edge, [RisePose]).
  final MotionPose pose;

  /// Page changes so far in this app run: the seed's second half. The
  /// switcher and the book route count it.
  static int turns = 0;

  /// Off in widget tests (their binding is not the app's), on in the app.
  /// A test that wants gags sets it.
  static bool? enabled;

  static bool get _on =>
      enabled ?? WidgetsBinding.instance is WidgetsFlutterBinding;

  /// The clock. A test sets it.
  static DateTime Function() now = DateTime.now;

  /// True from 01:00 to 04:59 by the phone's clock: the late night page.
  static bool get lateNight => isLateNight(now());

  /// Whether [time] is in the late night hours, 01:00 to 04:59.
  static bool isLateNight(DateTime time) => time.hour >= 1 && time.hour < 5;

  /// The spot of [spots] that page [pageKey] shows a critter on at change
  /// [turn], or null for none this time.
  static BookGagSpot? pick(String pageKey, int turn, List<BookGagSpot> spots) {
    if (spots.isEmpty || turn <= 0 || !_on) return null;
    // Late at night the sleeping cat is on every page that has a spot for it,
    // and the bird never comes (a page with no such spot picks as by day).
    if (lateNight) {
      for (final spot in spots) {
        if (spot.sleepy) return spot;
      }
    }
    final h = pencilHash(pencilHashText(pageKey) ^ turn);
    if (h % BookTokens.gagRatio != 0) return null;
    return spots[(h ~/ BookTokens.gagRatio) % spots.length];
  }

  @override
  Widget build(BuildContext context) {
    final picked = context
        .dependOnInheritedWidgetOfExactType<BookGagScope>()
        ?.gag;
    final page = BookPage.maybeOf(context);
    if (page == null || picked != spot) return const SizedBox.shrink();
    final critter = interactive
        ? child
        : ExcludeSemantics(child: IgnorePointer(child: child));
    if (AppMotion.of(context).reduced) return critter;
    return _GagPop(animation: page.gagAnimation, pose: pose, child: critter);
  }
}

/// Tells the [BookGag]s of a page which spot is picked this time. `BookPage`
/// puts it around its content.
class BookGagScope extends InheritedWidget {
  const BookGagScope({super.key, required this.gag, required super.child});

  final BookGagSpot? gag;

  @override
  bool updateShouldNotify(BookGagScope oldWidget) => gag != oldWidget.gag;
}

/// The critter pops up from its base and hops once (spring, one bounce) as
/// [animation] runs; at rest it is a plain child.
class _GagPop extends StatefulWidget {
  const _GagPop({
    required this.animation,
    required this.pose,
    required this.child,
  });

  final Animation<double> animation;
  final MotionPose pose;
  final Widget child;

  @override
  State<_GagPop> createState() => _GagPopState();
}

class _GagPopState extends State<_GagPop> {
  late bool _rest = widget.animation.isCompleted;

  @override
  void initState() {
    super.initState();
    widget.animation.addStatusListener(_onStatus);
  }

  @override
  void didUpdateWidget(_GagPop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.animation, widget.animation)) {
      oldWidget.animation.removeStatusListener(_onStatus);
      widget.animation.addStatusListener(_onStatus);
      _rest = widget.animation.isCompleted;
    }
  }

  void _onStatus(AnimationStatus status) {
    final rest = status == AnimationStatus.completed;
    if (rest != _rest && mounted) setState(() => _rest = rest);
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_onStatus);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MotionPoseBox(
    animation: widget.animation,
    pose: widget.pose,
    mode: _rest ? MotionPoseMode.rest : MotionPoseMode.play,
    hitAtRest: true,
    child: widget.child,
  );
}
