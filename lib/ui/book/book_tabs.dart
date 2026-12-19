import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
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
/// full width share; a label wraps to two lines and the strip grows for it,
/// so nothing clips at text scale 2.0.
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

  /// The height of the bar at rest with one-line labels, safe area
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
class _TabSlot extends StatelessWidget {
  const _TabSlot({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final BookTabItem item;
  final bool selected;
  final VoidCallback onTap;

  /// Height of the icon zone, and the icon's size at rest.
  static const double zone = 32, icon = 30, inDisc = 26;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final c = style.colors;
    return PencilPressable(
      onTap: onTap,
      selected: selected,
      semanticLabel: item.label,
      builder: (context, press, lift, focused) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: BookTokens.tabMinHeight),
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xs,
              BookTokens.stripPop + 10,
              AppSpacing.xs,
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
                          child: Stack(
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
                                size: rise > 0.5 ? inDisc : icon,
                                ink: rise > 0.5 ? c.noteInk : c.ink,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: pencilLabelStyle(
                    context,
                    AppTextSizes.caption,
                    selected ? c.ink : c.inkSoft,
                    weight: selected
                        ? AppFontWeights.title
                        : AppFontWeights.label,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The disc's box: its 21 dp tint, the paper margin and 2 dp to spare.
  static const double _disc = 60;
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
