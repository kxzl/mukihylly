// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../models/collection_entry.dart';
import '../../../models/mug.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../icons/pencil_icons.dart';
import '../../motion/motion.dart';
import '../../pencil/pencil.dart';
import '../../widgets/missing_mug.dart';
import '../../widgets/mug_picture.dart';
import '../../widgets/whole_name.dart';
import '../../widgets/yes_tick.dart';

/// What the page of a series shows of one mug's entry.
@immutable
class SeriesMugLook {
  const SeriesMugLook({
    this.copies = 0,
    this.wished = false,
    this.known = true,
  });

  factory SeriesMugLook.of(CollectionEntry? entry, {bool unknown = false}) =>
      SeriesMugLook(
        copies: entry?.mark == Mark.owned ? entry!.copies : 0,
        wished: entry?.mark == Mark.wishlist,
        known: !unknown,
      );

  /// How many the user has; 0 for a missing mug.
  final int copies;
  final bool wished;

  /// False when the saved mugs could not be read: nothing says "missing" then.
  final bool known;

  bool get owned => copies > 0;

  /// What a screen reader says for [mug]: name, year, have it or missing.
  String spoken(Mug mug) => [
    mug.localName,
    if (mug.year case final year?) '$year',
    if (owned)
      copies > 1 ? Strings.youHaveCount(copies) : Strings.youHaveIt
    else if (known)
      Strings.isMissing,
    if (wished) Strings.onYourWishlist,
  ].join(', ');

  @override
  bool operator ==(Object other) =>
      other is SeriesMugLook &&
      other.copies == copies &&
      other.wished == wished &&
      other.known == known;

  @override
  int get hashCode => Object.hash(copies, wished, known);
}

/// One mug on its step: in full colour with the tick, or pale in its dashed
/// line, with a heart when it is on the wishlist. It fills its cell, so the
/// room beside the mug takes the tap too.
class SeriesMugPiece extends StatelessWidget {
  const SeriesMugPiece({
    super.key,
    required this.mug,
    required this.size,
    required this.look,
    required this.onTap,
  });

  final Mug mug;
  final double size;
  final SeriesMugLook look;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _piece(context, context.pencil.clear);

  Widget _piece(BuildContext context, ClearLook clear) => PencilPressable(
    onTap: onTap,
    semanticLabel: look.spoken(mug),
    builder: (context, press, lift, focused) => ExcludeSemantics(
      child: Center(
        child: SizedBox.square(
          dimension: size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              PencilLiftChild(
                press: press,
                lift: lift,
                child: MarkHop(
                  active: look.owned,
                  child: MugHero(
                    mugId: mug.id,
                    spot: MugHeroSpot.list,
                    child: look.owned
                        ? MugPicture(mug: mug, size: size, dieCut: true)
                        : MissingMug(mug: mug, size: size),
                  ),
                ),
              ),
              if (clear.on && !look.owned && look.known)
                clear.isPlain
                    ? Positioned(
                        left: 0,
                        right: 0,
                        bottom: PencilPopUp.mugSlotRoom + size * .1,
                        child: const Center(child: _MissingWord()),
                      )
                    : const Positioned(
                        left: 0,
                        bottom: PencilPopUp.mugSlotRoom - 2,
                        child: _Empty(),
                      ),
              if (clear.on && look.wished && !look.owned)
                const Positioned(top: -6, right: 0, child: _Heart())
              else if (look.owned || look.wished)
                Positioned(
                  left: 0,
                  bottom: PencilPopUp.mugSlotRoom - 2,
                  child: look.owned ? const _Tick() : const _Heart(),
                ),
              if (look.copies > 1)
                Positioned(
                  top: -10,
                  right: -6,
                  child: PencilBadge(
                    label: Strings.copiesBadge(look.copies),
                    index: pencilHashText(mug.id),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The name of a mug, all of it, and its year, printed under its step. It
/// takes the same tap as the mug, which says both to a screen reader.
class SeriesMugName extends StatelessWidget {
  const SeriesMugName({super.key, required this.mug, required this.onTap});

  final Mug mug;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    return ExcludeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WholeName(
                mug.localName,
                joints: mug.nameJoints,
                align: TextAlign.center,
                style: pencilLabelStyle(context, AppTextSizes.bodySmall, c.ink),
              ),
              if (mug.year case final year?)
                Text(
                  year.toString(),
                  textAlign: TextAlign.center,
                  style: pencilLabelStyle(
                    context,
                    AppTextSizes.bodySmall,
                    c.inkSoft,
                    weight: AppFontWeights.body,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The line over the shelf that says what the tick, the dashed mug and the
/// heart mean. A screen reader hears the words on each mug instead.
class SeriesSigns extends StatelessWidget {
  const SeriesSigns({super.key});

  @override
  Widget build(BuildContext context) {
    final style = pencilLabelStyle(
      context,
      AppTextSizes.bodySmall,
      context.pencil.colors.ink,
    );
    Widget sign(Widget picture, String words) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.xs + 2,
      children: [
        picture,
        Flexible(child: Text(words, style: style)),
      ],
    );
    return ExcludeSemantics(
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          sign(const _Tick(), Strings.youHaveIt),
          sign(
            context.pencil.clear == ClearLook.book
                ? const _Empty()
                : const PencilIcon(
                    PencilGlyph.missing,
                    size: HomeBookTokens.seriesBadge,
                  ),
            Strings.isMissing,
          ),
          sign(const _Heart(), Strings.iWantIt),
        ],
      ),
    );
  }
}

/// The tick of a mug the user has, on a paper rim so it reads on any mug.
class _Tick extends StatelessWidget {
  const _Tick();

  @override
  Widget build(BuildContext context) => _disc(
    context,
    rim: context.pencil.clear.on
        ? context.pencil.colors.ink
        : context.pencil.colors.card,
    child: const YesTick(size: HomeBookTokens.seriesBadge - 4),
  );
}

/// Clear look A: the place of the tick, empty.
class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => _disc(
    context,
    rim: context.pencil.colors.ink,
    width: 4,
    child: const SizedBox.shrink(),
  );
}

/// Clear look B: the word on the mug.
class _MissingWord extends StatelessWidget {
  const _MissingWord();

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    return ColoredBox(
      color: c.ink,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            Strings.isMissing,
            maxLines: 1,
            style: pencilLabelStyle(
              context,
              AppTextSizes.word,
              c.paper,
              weight: AppFontWeights.title,
            ),
          ),
        ),
      ),
    );
  }
}

/// The heart of a missing mug on the wishlist.
class _Heart extends StatelessWidget {
  const _Heart();

  @override
  Widget build(BuildContext context) => _disc(
    context,
    rim: context.pencil.colors.ink,
    child: const PencilIcon(
      PencilGlyph.wishlistFilled,
      size: HomeBookTokens.seriesBadge - 8,
    ),
  );
}

Widget _disc(
  BuildContext context, {
  required Color rim,
  double width = 1.5,
  required Widget child,
}) => Container(
  width: HomeBookTokens.seriesBadge,
  height: HomeBookTokens.seriesBadge,
  alignment: Alignment.center,
  decoration: BoxDecoration(
    shape: BoxShape.circle,
    color: context.pencil.colors.card,
    border: Border.all(color: rim, width: width),
  ),
  child: child,
);
