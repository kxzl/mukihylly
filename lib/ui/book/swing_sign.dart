import 'dart:async';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../pencil/pencil.dart';
import 'book_chrome.dart';

/// The paper sign with the page title, with a little secret: tap it and it
/// swings once on its strings; tap it five times in a row (each within
/// [tapWindow] of the one before) and it turns over to its back, "Back soon,
/// gone for coffee", for [backHold], then turns back by itself or on the next
/// tap.
///
/// The sign is not a button: it takes taps but says nothing to a screen
/// reader (the title stays a header). It moves on rotation and a horizontal
/// squash only, never blocks a tap on anything else, and reacts only to a tap.
/// Reduced motion: no swing, and the back is a 150 ms fade.
class SwingSign extends StatefulWidget {
  const SwingSign({
    super.key,
    required this.title,
    required this.size,
    required this.stringLength,
    this.joints = const [],
  });

  final String title;
  final List<String> joints;
  final double size;
  final double stringLength;

  /// One swing: out, back through the middle and still. Under the 300 ms the
  /// style guide gives a motion that is not a page turn.
  static const Duration swingTime = Duration(milliseconds: 290);

  /// The turn over, in two halves of 110 ms.
  static const Duration flipTime = Duration(milliseconds: 220);

  /// Taps in a row that turn the sign over.
  static const int tapsToFlip = 5;

  /// A tap counts for the row only if the next one comes within this.
  static const Duration tapWindow = Duration(seconds: 2);

  /// How long the back stays up (its turn over included).
  static const Duration backHold = Duration(milliseconds: 2500);

  /// The widest swing, in radians (about 9 degrees).
  static const double swingAngle = 0.16;

  /// The sign's rotation [t] (0 to 1) into a swing: out, back and a little
  /// past, ending flat.
  static double swingAt(double t) =>
      swingAngle * (1 - t) * math.sin(2 * math.pi * 1.5 * t);

  @override
  State<SwingSign> createState() => _SwingSignState();
}

class _SwingSignState extends State<SwingSign> with TickerProviderStateMixin {
  late final AnimationController _swing = AnimationController(
    vsync: this,
    duration: SwingSign.swingTime,
  );

  /// 0 is the front, 1 the back.
  late final AnimationController _flip = AnimationController(
    vsync: this,
    duration: SwingSign.flipTime,
  );

  int _taps = 0;
  Timer? _tapTimer;
  Timer? _backTimer;
  bool _back = false;

  @override
  void dispose() {
    _tapTimer?.cancel();
    _backTimer?.cancel();
    _swing.dispose();
    _flip.dispose();
    super.dispose();
  }

  void _onTap() {
    if (_back) {
      _showFront();
      return;
    }
    _tapTimer?.cancel();
    if (++_taps >= SwingSign.tapsToFlip) {
      _taps = 0;
      _showBack();
      return;
    }
    _tapTimer = Timer(SwingSign.tapWindow, () => _taps = 0);
    if (!AppMotion.of(context).reduced) _swing.forward(from: 0);
  }

  void _showBack() {
    final motion = AppMotion.of(context);
    _flip.duration = motion.reduced ? motion.fade : SwingSign.flipTime;
    _back = true;
    _flip.forward();
    _backTimer?.cancel();
    _backTimer = Timer(SwingSign.backHold, _showFront);
  }

  void _showFront() {
    _backTimer?.cancel();
    if (!_back) return;
    _back = false;
    _flip.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.of(context).reduced;
    final front = PencilSignTitle(
      widget.title,
      joints: widget.joints,
      size: widget.size,
      stringLength: widget.stringLength,
    );
    final back = ExcludeSemantics(child: _backFace(context));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: _onTap,
      child: AnimatedBuilder(
        animation: Listenable.merge([_swing, _flip]),
        child: front,
        builder: (context, front) {
          final v = _flip.value;
          final Widget faces;
          if (reduced) {
            // The two faces cross-fade; the front keeps the sign's size.
            faces = Stack(
              alignment: Alignment.topCenter,
              clipBehavior: Clip.none,
              children: [
                FadeTransition(
                  opacity: _flip.drive(Tween<double>(begin: 1, end: 0)),
                  child: front,
                ),
                Positioned.fill(
                  child: FadeTransition(opacity: _flip, child: back),
                ),
              ],
            );
          } else {
            // Turned about its vertical middle: a squash to nothing and back.
            // The front stays in the tree so the sign keeps its size.
            final squash = math.max((1 - 2 * v).abs(), 0.0001);
            final showBack = v >= 0.5;
            faces = Stack(
              alignment: Alignment.topCenter,
              clipBehavior: Clip.none,
              children: [
                Transform.scale(
                  scaleX: showBack ? 0.0001 : squash,
                  child: front,
                ),
                if (showBack)
                  Positioned.fill(
                    child: Transform.scale(scaleX: squash, child: back),
                  ),
              ],
            );
          }
          return Transform.rotate(
            angle: SwingSign.swingAt(_swing.value),
            alignment: Alignment.topCenter,
            child: faces,
          );
        },
      ),
    );
  }

  /// The back of the sign, as wide as the header lets it be, so the words
  /// wrap to two lines instead of shrinking the title row.
  Widget _backFace(BuildContext context) {
    final room =
        MediaQuery.sizeOf(context).width -
        2 * BookHeader.side -
        BookGutter.width -
        BookTokens.stackEdge;
    return OverflowBox(
      minWidth: 0,
      maxWidth: room.clamp(160.0, 320.0),
      minHeight: 0,
      maxHeight: double.infinity,
      alignment: Alignment.topCenter,
      child: PencilSignTitle(
        Strings.signBack,
        size: widget.size,
        stringLength: widget.stringLength,
      ),
    );
  }
}
