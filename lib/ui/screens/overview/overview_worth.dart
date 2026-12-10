// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../models/app_settings.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../book/book.dart';
import 'overview_stats.dart';
import 'price_tag.dart';
import 'printed.dart';

/// True when at least one owned mug has a value, so the fine print about
/// values has something to say.
bool hasAnyValue(OverviewStats stats) => stats.owned > stats.noValue;

/// The worth of the collection, printed flat: the label, the amount big in
/// the hand font and, only when some owned mug has a value, the fine print
/// (how many values come from the rough guide, how many mugs have none). A
/// blank price tag stands beside the amount ([OverviewPriceTag]); the text
/// is on the page and never moves. The amount is one line that shrinks to
/// fit.
class OverviewWorth extends StatelessWidget {
  const OverviewWorth({super.key, required this.stats, required this.currency});

  final OverviewStats stats;
  final DisplayCurrency currency;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = context.pencil.colors;
    final big = stats.total > 0
        ? Strings.overviewAbout(Strings.money(stats.total, currency))
        : Strings.overviewNoWorth;
    final small = printedMeta(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: AppSpacing.m,
          children: [
            Expanded(
              // One reading: the label, then the amount.
              child: Semantics(
                container: true,
                label: printedLabel(Strings.overviewWorth, big),
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.xs,
                  children: [
                    Text(
                      Strings.overviewWorth,
                      style: text.labelLarge!.copyWith(color: c.ink),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        big,
                        maxLines: 1,
                        style: text.displayLarge!.copyWith(color: c.ink),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const HungPriceTag(),
          ],
        ),
        if (hasAnyValue(stats)) ...[
          Text(
            Strings.overviewFromGuide(stats.fromGuide, stats.owned),
            style: small,
          ),
          Text(Strings.overviewNoValue(stats.noValue), style: small),
          Text(Strings.overviewNote, style: small),
        ],
      ],
    );
  }
}

/// The price tag hung from a printed string, hinged at its top: the string
/// reaches down to the tag's punched hole and is knotted in it. The tag
/// swings up on the string's end as the page stands. Hidden from screen
/// readers.
class HungPriceTag extends StatelessWidget {
  const HungPriceTag({super.key});

  /// The string above the tag's top edge, in dp.
  static const double string = 22;

  /// The hole sits this far down the tag, as a share of its height (the
  /// tag paints it there).
  static const double _holeAt = 0.16;

  /// The tag's own shape below the string, for the flat shadow.
  static Path _shadow(Size size) =>
      OverviewPriceTag.shape(Size(size.width, size.height - string))
          .shift(const Offset(0, string));

  @override
  Widget build(BuildContext context) {
    final tag = DetailBookTokens.priceTag;
    return StandUp(
      depth: BookDepth.floor,
      hinge: Alignment.topCenter,
      shadow: const PaperShadow.path(_shadow),
      child: ExcludeSemantics(
        child: SizedBox(
          width: tag.width,
          height: tag.height + string,
          child: Stack(
            children: [
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: OverviewPriceTag(),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _StringPainter(
                    ink: context.pencil.colors.ink.withValues(
                      alpha: context.pencil.lineAlpha,
                    ),
                    holeY: string + tag.height * _holeAt,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StringPainter extends CustomPainter {
  _StringPainter({required this.ink, required this.holeY});

  final Color ink;
  final double holeY;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    final paint = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(x, 0), Offset(x, holeY - 3), paint);
    // The knot in the hole.
    canvas.drawCircle(
      Offset(x, holeY),
      2.6,
      paint..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_StringPainter old) =>
      old.ink != ink || old.holeY != holeY;
}
