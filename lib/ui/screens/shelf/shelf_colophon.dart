// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../config.dart';
import '../../../strings.dart';
import '../../catalog_refresh_scope.dart';
import '../../routes.dart';
import '../../../theme/app_theme.dart';
import '../../icons/pencil_icons.dart';
import '../../pencil/pencil.dart';
import '../missing/dotted_rule.dart';

/// The last page of a long shelf, like the back of a book: a dotted rule, a
/// small pencil mug, "That is every mug on your shelf." and "Fin.", the
/// book's small print and, under it, the sponsors: their names (from the list
/// kept on the phone) as small pencil signatures, a few each day so every name
/// comes round, or, while there is no one yet, a gentle "Your name could be
/// here." that opens the sponsors page. A thank-you only: nothing is unlocked
/// by it, and a build without [AppConfig.sponsors] leaves the sponsors out.
/// Printed flat on the page, static, and only built when the shelf is
/// longer than one screen ([ShelfView]).
class ShelfColophon extends StatelessWidget {
  const ShelfColophon({super.key});

  /// The most sponsor names shown at once.
  static const int maxNames = 6;

  /// The clock that picks the day's names. A test sets it.
  static DateTime Function() now = DateTime.now;

  /// Up to [maxNames] of [names] for the day [today]: the list read round from
  /// a start that moves on by one name a day, so over time every name shows.
  static List<String> namesFor(List<String> names, DateTime today) {
    if (names.length <= maxNames) return names;
    final day = DateTime.utc(
      today.year,
      today.month,
      today.day,
    ).difference(DateTime.utc(2000)).inDays;
    final start = day % names.length;
    return [
      for (var i = 0; i < maxNames; i++) names[(start + i) % names.length],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ink = context.pencil.colors.ink;
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.l,
        AppSpacing.l,
        AppSpacing.l,
        AppSpacing.m,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const DottedRule(),
          const SizedBox(height: AppSpacing.m),
          PencilIcon(PencilGlyph.mug, size: 48, ink: ink),
          const SizedBox(height: AppSpacing.s),
          Text(
            Strings.colophonEnd,
            textAlign: TextAlign.center,
            style: theme.bodyLarge?.copyWith(color: ink),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            Strings.colophonFin,
            textAlign: TextAlign.center,
            style: theme.headlineSmall?.copyWith(color: ink),
          ),
          const SizedBox(height: AppSpacing.m),
          Text(
            Strings.colophonPrint,
            textAlign: TextAlign.center,
            style: pencilLabelStyle(
              context,
              AppTextSizes.tag,
              ink,
              weight: AppFontWeights.body,
            ),
          ),
          if (AppConfig.sponsors) ...[
            const SizedBox(height: AppSpacing.m),
            _Sponsors(ink: ink),
          ],
        ],
      ),
    );
  }
}

/// The sponsors' signatures, or the invitation while there are none.
class _Sponsors extends StatelessWidget {
  const _Sponsors({required this.ink});

  final Color ink;

  @override
  Widget build(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<CatalogRefreshScope>();
    final names = scope?.notifier?.sponsors.names ?? const <String>[];
    final theme = Theme.of(context).textTheme;
    final small = pencilLabelStyle(
      context,
      AppTextSizes.tag,
      ink,
      weight: AppFontWeights.body,
    );
    if (names.isEmpty) {
      return GestureDetector(
        key: const ValueKey('sponsors-invite'),
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).pushNamed(AppRoutes.sponsors),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.tap),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                Strings.sponsorsNameHere,
                textAlign: TextAlign.center,
                style: theme.titleLarge?.copyWith(color: ink),
              ),
              Text(
                Strings.sponsorsNameHereMore,
                textAlign: TextAlign.center,
                style: small.copyWith(decoration: TextDecoration.underline),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          Strings.sponsorsThanksLine,
          textAlign: TextAlign.center,
          style: small,
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: AppSpacing.m,
          runSpacing: AppSpacing.xs,
          children: [
            for (final name in ShelfColophon.namesFor(
              names,
              ShelfColophon.now(),
            ))
              Transform.rotate(
                angle: pencilTilt(pencilHashText(name), -0.06, 0.06),
                child: Text(
                  name,
                  style: theme.titleLarge?.copyWith(color: ink),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
