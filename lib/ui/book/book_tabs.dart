import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../ui_scale.dart';
import 'tab_strip_painters.dart';

/// One index tab: its glyph, its label and the note tint of its paper.
@immutable
class BookTabItem {
  const BookTabItem(this.glyph, this.label, this.tint);

  final PencilGlyph glyph;
  final String label;
  final PencilTint tint;
}

/// The bottom bar (owner pick B, 2026-12-19; it replaced the D2 index tabs):
/// a short torn paper strip floating above the bottom edge, three pencil
/// icons with labels. The top edge is torn, the sides and bottom are scissor
/// cut. The chosen item is a die-cut sticker disc, in its tint, that pops
/// out of the strip with a flat shadow (`TornStripPainter`,
/// `StickerDiscPainter`: cached pictures, no blur, no layer).
///
/// Every slot is at least `BookTokens.tabMinHeight` tall and the strip's
/// full width share; a label stays on one line and shrinks to fit,
/// so no word breaks or clips at text scale 2.0.
///
/// A newly chosen item rises into its disc with one overshoot
/// (`BookMotion.tabSpringCurve`, `tabSpringEnd`); the one it replaces sinks
/// back. A transform only: no layout moves. Reduced motion: it jumps.
class BookTabs extends StatelessWidget {
  const BookTabs({
    super.key,
    required this.selected,
    required this.onSelected,
    required this.items,
  });

  final int selected;
  final ValueChanged<int> onSelected;
  final List<BookTabItem> items;

  /// The room the tabs take at the foot of the page under [context]
  /// (including the bottom safe area), or 0 on a page without tabs.
  /// `BookPage` already pads the end of its floor by it; use it for things
  /// that float over the page (a toast).
  static double insetOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<BookTabsInset>()
          ?.notifier
          ?.value ??
      0;

  /// The height of the bar at rest safe area
  /// excluded: the disc's pop, the strip and its float.
  static const double restHeight =
      BookTokens.stripPop + BookTokens.stripBody + BookTokens.stripFloat;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.s,
        right: AppSpacing.s,
        bottom: MediaQuery.paddingOf(context).bottom + BookTokens.stripFloat,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: BookTokens.stripWidth),
          child: CustomPaint(
            painter: TornStripPainter(style, topInset: BookTokens.stripPop),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < items.length; i++)
                    Expanded(
                      child: _TabSlot(
                        item: items[i],
                        selected: i == selected,
                        onTap: () => onSelected(i),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tells the pages under it how much room their tabs take
/// ([BookTabs.insetOf]). `BookPage` measures its tabs after layout and sets
/// the value.
class BookTabsInset extends InheritedNotifier<ValueNotifier<double>> {
  const BookTabsInset({
    super.key,
    required ValueNotifier<double> inset,
    required super.child,
  }) : super(notifier: inset);
}

/// One slot of the strip: the disc room above, the icon, the label.
///
/// A tap on the slot that is already chosen changes nothing on the page, but
/// the sticker answers: its corner lifts and it wobbles ([TabPeel.wobble],
/// 220 ms); five quick taps ([TabPeel.taps] within [TabPeel.window]) peel it
/// off for a beat and press it back. Transform only. Reduced motion: the
/// sticker dims for 150 ms.
class _TabSlot extends StatefulWidget {
  const _TabSlot({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final BookTabItem item;
  final bool selected;
  final VoidCallback onTap;

  /// Height of the icon zone, and the icon's size at rest.
  static const double zone = 36, icon = AppIconSizes.medium;

  @override
  State<_TabSlot> createState() => _TabSlotState();
}

/// The numbers of the sticker's answer to a tap on the chosen tab.
abstract final class TabPeel {
  /// The wobble: out to [wobbleAngle] and back, in 220 ms.
  static const Duration wobble = Duration(milliseconds: 220);

  /// The widest wobble, in radians (about 18 degrees).
  static const double wobbleAngle = 0.314;

  /// The peel: 250 ms off, [hold] off, 200 ms back.
  static const Duration off = Duration(milliseconds: 250);
  static const Duration hold = Duration(milliseconds: 400);
  static const Duration back = Duration(milliseconds: 200);

  /// Taps in a row (each within [window] of the one before) that peel it off.
  static const int taps = 5;
  static const Duration window = Duration(milliseconds: 1200);

  /// The wobble's turn at [t] (0 to 1): there and back with a small overshoot.
  static double wobbleAt(double t) =>
      wobbleAngle * math.sin(math.pi * 2 * t) * (1 - t);
}

class _TabSlotState extends State<_TabSlot> with TickerProviderStateMixin {
  late final AnimationController _wobble = AnimationController(
    vsync: this,
    duration: TabPeel.wobble,
  );
  late final AnimationController _peel = AnimationController(vsync: this);

  /// The disc's box: its 21 dp tint, the paper margin and 2 dp to spare.
  static const double _disc = 60;

  /// Reduced motion: the sticker dims to half and back.
  late final Animation<double> _dim = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.5), weight: 1),
    TweenSequenceItem(tween: Tween(begin: 0.5, end: 1.0), weight: 1),
  ]).animate(_wobble);

  int _taps = 0;
  Timer? _window;
  Timer? _hold;

  @override
  void dispose() {
    _window?.cancel();
    _hold?.cancel();
    _wobble.dispose();
    _peel.dispose();
    super.dispose();
  }

  void _tap() {
    widget.onTap();
    if (!widget.selected) {
      _taps = 0;
      return;
    }
    final reduced = AppMotion.of(context).reduced;
    _window?.cancel();
    if (++_taps >= TabPeel.taps) {
      _taps = 0;
      if (reduced) {
        _wobble.duration = AppMotion.of(context).fade;
        _wobble.forward(from: 0);
      } else {
        _peelOff();
      }
      return;
    }
    _window = Timer(TabPeel.window, () => _taps = 0);
    if (reduced) {
      _wobble.duration = AppMotion.of(context).fade;
    } else {
      _wobble.duration = TabPeel.wobble;
    }
    _wobble.forward(from: 0);
  }

  void _peelOff() {
    _hold?.cancel();
    _peel.animateTo(1, duration: TabPeel.off, curve: Curves.easeOut);
    _hold = Timer(TabPeel.off + TabPeel.hold, () {
      if (mounted) {
        _peel.animateTo(0, duration: TabPeel.back, curve: Curves.easeIn);
      }
    });
  }

  /// Wraps the sticker in its wobble and peel.
  Widget _sticker(Widget child) {
    final reduced = AppMotion.of(context).reduced;
    return AnimatedBuilder(
      animation: Listenable.merge([_wobble, _peel]),
      child: child,
      builder: (context, child) {
        if (reduced) {
          return FadeTransition(opacity: _dim, child: child);
        }
        final p = _peel.value;
        return Transform.translate(
          offset: Offset(0, -14 * p),
          child: Transform.rotate(
            angle: TabPeel.wobbleAt(_wobble.value) - 0.5 * p,
            alignment: Alignment.bottomLeft,
            child: Transform.scale(scale: 1 + 0.18 * p, child: child),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final selected = widget.selected;
    const zone = _TabSlot.zone, icon = _TabSlot.icon;
    final style = context.pencil;
    final c = style.colors;
    return PencilPressable(
      onTap: _tap,
      selected: selected,
      semanticLabel: item.label,
      builder: (context, press, lift, focused) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: BookTokens.tabMinHeight),
        child: ExcludeSemantics(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              style.clear.on ? AppSpacing.s : AppSpacing.xs,
              BookTokens.stripPop + 10,
              style.clear.on ? AppSpacing.s : AppSpacing.xs,
              AppSpacing.s - 3,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: zone,
                  child: _TabRise(
                    up: selected,
                    builder: (context, rise) => Transform.translate(
                      offset: Offset(0, -BookTokens.tabRise * rise),
                      child: Center(
                        key: ValueKey('tab-icon-${item.label}'),
                        child: OverflowBox(
                          maxWidth: _disc,
                          maxHeight: _disc,
                          child: _sticker(
                            Stack(
                              alignment: Alignment.center,
                              children: [
                                if (rise > 0.02)
                                  Transform.scale(
                                    scale: math.min(rise, 1.1),
                                    child: SizedBox.square(
                                      dimension: _disc,
                                      child: CustomPaint(
                                        painter: StickerDiscPainter(
                                          style,
                                          tint: item.tint,
                                        ),
                                      ),
                                    ),
                                  ),
                                PencilIcon(
                                  item.glyph,
                                  size: icon,
                                  ink: rise <= 0.5
                                      ? c.ink
                                      : style.clear.isPlain
                                      ? c.paper
                                      : c.noteInk,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                // One line that shrinks: a word never breaks or is cut.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    item.label,
                    maxLines: 1,
                    softWrap: false,
                    textScaler: cappedTextScaler(context, AppTextSizes.word),
                    style: pencilLabelStyle(
                      context,
                      AppTextSizes.word,
                      selected || style.clear.on ? c.ink : c.inkSoft,
                      weight: selected
                          ? AppFontWeights.title
                          : AppFontWeights.label,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Drives the rise of a chosen item: 0 at rest, 1 in its disc, with the
/// spring (one overshoot). It keeps running across a change, so the item
/// that is no longer chosen sinks back.
class _TabRise extends StatefulWidget {
  const _TabRise({required this.up, required this.builder});

  final bool up;
  final Widget Function(BuildContext context, double rise) builder;

  @override
  State<_TabRise> createState() => _TabRiseState();
}

class _TabRiseState extends State<_TabRise>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rise = AnimationController(
    vsync: this,
    duration: const Duration(
      milliseconds: BookMotion.tabSpringEnd - BookMotion.tabSpringStart,
    ),
    value: widget.up ? 1 : 0,
  );
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _rise,
    curve: BookMotion.tabSpringCurve,
    reverseCurve: Curves.easeIn,
  );

  @override
  void didUpdateWidget(_TabRise oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.up == widget.up) return;
    if (AppMotion.of(context).reduced) {
      _rise.value = widget.up ? 1 : 0;
    } else if (widget.up) {
      _rise.forward();
    } else {
      _rise.reverse();
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _rise.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _curve,
    builder: (context, _) => widget.builder(context, _curve.value),
  );
}
