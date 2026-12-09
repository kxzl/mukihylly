import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';

/// One index tab: its glyph, its label and the note tint of its paper.
@immutable
class BookTabItem {
  const BookTabItem(this.glyph, this.label, this.tint);

  final PencilGlyph glyph;
  final String label;
  final PencilTint tint;
}

/// The index tabs that stick out of the page stack at the bottom edge (owner
/// decision D2): one per item, side by side. The selected tab stands
/// `BookTokens.tabSpring` higher, on its tint; the others sit lower on cut
/// paper. Each is at least `BookTokens.tabMinHeight` tall, its label wraps to
/// two lines and the tab grows for it, so nothing clips at text scale 2.0.
///
/// A newly selected tab springs up with one overshoot
/// (`BookMotion.tabSpringCurve`, `tabSpringEnd`); the one it replaces drops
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
  /// Replaces `HomeNavInset` and `pageBottomInset`. `BookPage` already pads
  /// the end of its floor by it; use it for things that float over the page
  /// (a toast).
  static double insetOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<BookTabsInset>()
          ?.notifier
          ?.value ??
      0;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final c = style.colors;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(
                    top: BookTokens.tabSpring,
                    left: AppSpacing.xs / 2,
                    right: AppSpacing.xs / 2,
                  ),
                  child: _TabRise(
                    up: i == selected,
                    child: PencilPressable(
                      onTap: () => onSelected(i),
                      selected: i == selected,
                      semanticLabel: items[i].label,
                      builder: (context, press, lift, focused) => CustomPaint(
                        painter: IndexTabPainter(
                          fill: i == selected
                              ? c.noteFill(items[i].tint)
                              : c.card,
                          line: c.pencil,
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: BookTokens.tabMinHeight,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.xs,
                              AppSpacing.xs,
                              AppSpacing.xs,
                              AppSpacing.xs,
                            ),
                            child: ExcludeSemantics(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  PencilIcon(
                                    items[i].glyph,
                                    size: 20,
                                    ink: i == selected ? c.noteInk : c.ink,
                                  ),
                                  Text(
                                    items[i].label,
                                    maxLines: 2,
                                    textAlign: TextAlign.center,
                                    overflow: TextOverflow.ellipsis,
                                    style: pencilLabelStyle(
                                      context,
                                      AppTextSizes.caption,
                                      i == selected ? c.noteInk : c.ink,
                                      weight: i == selected
                                          ? AppFontWeights.title
                                          : AppFontWeights.label,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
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

/// An index tab: a band with its top corners cut at a slant, open at the
/// bottom where it goes into the page stack.
class IndexTabPainter extends CustomPainter {
  IndexTabPainter({required this.fill, required this.line});

  final Color fill;
  final Color line;

  /// How far in the slanted top corners go.
  static const double slant = 6;

  /// The tab's outline in a box of [size].
  static Path shape(Size size) => Path()
    ..moveTo(0, size.height)
    ..lineTo(slant, 0)
    ..lineTo(size.width - slant, 0)
    ..lineTo(size.width, size.height);

  @override
  void paint(Canvas canvas, Size size) {
    final path = shape(size);
    canvas.drawPath(Path.from(path)..close(), Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = PencilTokens.lineWidth
        ..color = line,
    );
  }

  @override
  bool shouldRepaint(IndexTabPainter old) =>
      old.fill != fill || old.line != line;
}

/// Raises its tab by `BookTokens.tabSpring` when [up], with the spring.
class _TabRise extends StatefulWidget {
  const _TabRise({required this.up, required this.child});

  final bool up;
  final Widget child;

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
  late final Animation<double> _curve = CurvedAnimation(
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
    _rise.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _curve,
    child: widget.child,
    builder: (context, child) => Transform.translate(
      offset: Offset(0, -BookTokens.tabSpring * _curve.value),
      child: child,
    ),
  );
}
