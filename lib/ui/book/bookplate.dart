import 'dart:async';

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../collection_scope.dart';
import '../icons/pencil_icons.dart';

/// Follows how far the finger has pulled a scroll view past its top, with
/// either kind of physics, and says when the pull has gone far enough
/// ([open]) and when the finger lets go.
///
/// Bouncing physics (iPhone) move the position itself past the top: the pull
/// is how far out of range it is. Clamping physics (Android) stay put and send
/// overscroll notifications while a finger drags: the pull adds them up and
/// gives back what the finger takes back. Neither touches the physics.
class TopPull extends ChangeNotifier implements ValueListenable<bool> {
  TopPull({this.threshold = defaultThreshold});

  /// About how far the page is pulled for the bookplate, in dp.
  static const double defaultThreshold = 64;

  /// How far the pull has to reach, in dp.
  final double threshold;

  double _pull = 0;
  bool _open = false;

  /// The pull so far, in dp, 0 when the finger is up.
  double get pull => _pull;

  /// True from the moment the pull reaches [threshold] until the finger lets go.
  @override
  bool get value => _open;

  /// Reads a scroll notification of the page's own list. Returns nothing: the
  /// notification goes on to the ancestors.
  void handle(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return;
    final m = n.metrics;
    if (n is OverscrollNotification) {
      // Clamping physics at the top, a finger dragging.
      if (n.dragDetails != null && n.overscroll < 0) {
        _set(_pull - n.overscroll);
      }
    } else if (n is ScrollUpdateNotification) {
      if (m.pixels < m.minScrollExtent) {
        // Bouncing physics: the position is out of range.
        if (n.dragDetails != null) {
          _set(m.minScrollExtent - m.pixels);
        } else {
          _release();
        }
      } else if (n.dragDetails != null && _pull > 0) {
        // The finger comes back up the page: it gives back what it pulled.
        final delta = n.scrollDelta ?? 0;
        if (delta > 0) _set(_pull - delta);
      }
    } else if (n is ScrollEndNotification) {
      _release();
    } else if (n is UserScrollNotification &&
        n.direction == ScrollDirection.idle) {
      _release();
    }
  }

  void _set(double pull) {
    _pull = pull < 0 ? 0 : pull;
    // Once open it stays open until the finger lets go, so a wobble round the
    // line does not make the plate flutter.
    final open = _open ? _pull > threshold / 2 : _pull >= threshold;
    if (open != _open) {
      _open = open;
      notifyListeners();
    }
  }

  void _release() {
    _pull = 0;
    if (_open) {
      _open = false;
      notifyListeners();
    }
  }
}

/// Shows [child] (the bookplate) under the title sign while [pull] is open: it
/// slides down from under the header in `AppMotion.noteIn` and back up in
/// `AppMotion.noteOut` when the finger lets go. It sits where [top] says (the
/// bottom of the header), takes no touches and says nothing to a screen reader.
///
/// Reduced motion: no slide. The plate fades in at the pull, stays
/// [reducedHold], fades out, and shows again only after the finger has let go.
class PullReveal extends StatefulWidget {
  const PullReveal({super.key, required this.pull, required this.child});

  final ValueListenable<bool> pull;
  final Widget child;

  /// How long the plate stays under reduced motion.
  static const Duration reducedHold = Duration(milliseconds: 1500);

  @override
  State<PullReveal> createState() => _PullRevealState();
}

class _PullRevealState extends State<PullReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  Timer? _hold;
  bool _reduced = false;
  AppMotion _motion = AppMotion.standard;

  @override
  void initState() {
    super.initState();
    widget.pull.addListener(_onPull);
  }

  @override
  void didUpdateWidget(PullReveal old) {
    super.didUpdateWidget(old);
    if (!identical(old.pull, widget.pull)) {
      old.pull.removeListener(_onPull);
      widget.pull.addListener(_onPull);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion = AppMotion.of(context);
    _reduced = _motion.reduced;
  }

  @override
  void dispose() {
    widget.pull.removeListener(_onPull);
    _hold?.cancel();
    _c.dispose();
    super.dispose();
  }

  void _onPull() {
    if (widget.pull.value) {
      _hold?.cancel();
      if (_reduced) {
        _c.animateTo(1, duration: _motion.fade, curve: Curves.linear);
        _hold = Timer(PullReveal.reducedHold, _hide);
      } else {
        _c.animateTo(1, duration: _motion.noteIn, curve: _motion.noteCurve);
      }
    } else if (!_reduced) {
      _hide();
    }
  }

  void _hide() {
    if (!mounted) return;
    _c.animateTo(
      0,
      duration: _reduced ? _motion.fade : _motion.noteOut,
      curve: Curves.linear,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: IgnorePointer(
        child: ClipRect(
          child: AnimatedBuilder(
            animation: _c,
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Center(child: widget.child),
            ),
            builder: (context, child) {
              final v = _c.value;
              if (v <= 0) return const SizedBox(width: double.infinity);
              if (_reduced) {
                return FadeTransition(opacity: _c, child: child);
              }
              return FractionalTranslation(
                translation: Offset(0, v - 1),
                child: child,
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The bookplate: a lavender card with a double pencil frame, "Ex libris" in
/// hand lettering and a line saying how many mugs are on the shelf. Reads
/// the collection, so the number is always right.
class ShelfBookplate extends StatelessWidget {
  const ShelfBookplate({super.key});

  /// The widest the card gets, in dp.
  static const double maxWidth = 260;

  @override
  Widget build(BuildContext context) {
    final count = CollectionScope.of(context).ownedCount;
    if (count == 0) return const SizedBox.shrink();
    return Bookplate(
      title: Strings.bookplateTitle,
      line: Strings.bookplateMugs(count),
    );
  }
}

/// A bookplate card with a [title] and one [line] under it.
class Bookplate extends StatelessWidget {
  const Bookplate({super.key, required this.title, required this.line});

  final String title;
  final String line;

  @override
  Widget build(BuildContext context) {
    final colors = context.pencil.colors;
    final theme = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: ShelfBookplate.maxWidth),
      child: CustomPaint(
        painter: BookplatePainter(
          fill: colors.noteFill(PencilTint.lavender),
          line: colors.pencil,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.m,
            vertical: AppSpacing.s,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.xs,
                children: [
                  PencilIcon(PencilGlyph.mug, size: 24, ink: colors.noteInk),
                  Flexible(
                    child: Text(
                      title,
                      style: theme.titleLarge?.copyWith(color: colors.noteInk),
                    ),
                  ),
                ],
              ),
              Text(
                line,
                textAlign: TextAlign.center,
                style: theme.labelLarge?.copyWith(color: colors.noteInk),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A bookplate's paper: flat fill, a pencil outline and a thinner frame inside
/// it. No shadow, no blur.
class BookplatePainter extends CustomPainter {
  BookplatePainter({required this.fill, required this.line});

  final Color fill;
  final Color line;

  /// Corner radius of the card, and the gap to the inner frame, in dp.
  static const double radius = 6, inset = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final outer = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(PencilTokens.lineWidth / 2),
      const Radius.circular(radius),
    );
    canvas.drawRRect(outer, Paint()..color = fill);
    canvas.drawRRect(
      outer,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = PencilTokens.lineWidth
        ..color = line,
    );
    canvas.drawRRect(
      outer.deflate(inset),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = line.withValues(alpha: 0.55),
    );
  }

  @override
  bool shouldRepaint(BookplatePainter old) =>
      old.fill != fill || old.line != line;
}
