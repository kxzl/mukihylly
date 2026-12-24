import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../theme/app_theme.dart';
import '../book/paper_shadow.dart';
import '../icons/pencil_icons.dart';
import '../ui_scale.dart';
import '../widgets/whole_name.dart';
import 'pencil_cache.dart';
import 'pencil_geometry.dart';
import 'pencil_painters.dart';
import 'pencil_press.dart';

typedef _T = PencilTokens;

/// A kit label style: the theme's Nunito at [size] and [weight] in [color].
/// Real text, never baked into a picture.
TextStyle pencilLabelStyle(
  BuildContext context,
  double size,
  Color color, {
  FontWeight weight = AppFontWeights.label,
}) => PencilStyle.label(
  Theme.of(context).textTheme.labelLarge ?? const TextStyle(),
  size,
  color,
  weight: weight,
);

final Map<(String, TextStyle, TextScaler, int, double), Size> _labelSizes = {};

/// The ellipsis after the last line a label may take.
const String _ellipsis = '\u2026';

/// The laid-out size of [label] in at most [maxLines] lines of at most
/// [maxWidth] (its longest line), remembered so a scrolling list does not
/// lay out the same name again (at most 512 kept).
Size _measureLabel(
  String label,
  TextStyle style,
  TextScaler scaler, {
  int maxLines = 1,
  double maxWidth = double.infinity,
}) => _labelSizes[(label, style, scaler, maxLines, maxWidth)] ??= () {
  if (_labelSizes.length >= 512) _labelSizes.clear();
  final tp = TextPainter(
    text: TextSpan(text: label, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: maxLines,
    ellipsis: maxLines > 1 ? _ellipsis : null,
    textWidthBasis: TextWidthBasis.longestLine,
  )..layout(maxWidth: maxWidth);
  final size = tp.size;
  tp.dispose();
  return size;
}();

/// The page with no scene behind it: paper plus the faint grain tile.
///
/// On a hot reload it empties the picture cache and the grain tints, so an
/// edited painter or token shows at once (debug only; there is no reload in
/// release).
class PaperPage extends StatefulWidget {
  const PaperPage({super.key, this.child});

  final Widget? child;

  @override
  State<PaperPage> createState() => _PaperPageState();
}

class _PaperPageState extends State<PaperPage> {
  @override
  void reassemble() {
    super.reassemble();
    pencilReassemble();
  }

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: PaperPainter(context.pencil), child: widget.child);
}

/// A cut-out card: scissor edge, flat sliver, 88 percent rim around a solid
/// core, two-pass outline. With [index] it tilts by the index hash (0.6 to
/// 1.2 degrees, at most 0.6 when [carriesText]). With [onTap] it lifts when
/// pressed, and is one button for a screen reader: it then needs a
/// [semanticLabel], and must hold no tappable child (a button inside a
/// tappable card merges into it and cannot be reached on its own).
class PencilCard extends StatelessWidget {
  const PencilCard({
    super.key,
    this.child,
    this.padding = const EdgeInsets.all(AppSpacing.m),
    this.index,
    this.carriesText = true,
    this.onTap,
    this.semanticLabel,
    this.tint,
  }) : assert(
         onTap == null || semanticLabel != null,
         'A tappable PencilCard needs a semanticLabel',
       );

  final Widget? child;
  final EdgeInsetsGeometry padding;

  /// A card in a note tint (lamp, lavender, spruce, heart; the dimmed night
  /// version at night), for stat tiles. Ink text keeps full contrast on it.
  /// Null: card paper.
  final PencilTint? tint;

  /// The list index: seeds the cut and the tilt, so they stay put on scroll.
  final int? index;
  final bool carriesText;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final i = index;
    final seed = i == null ? 1 : 1 + pencilHash(i) % 3;
    final radius = _T.cardRadius + seed % 3 * 2;
    Widget piece(Animation<double>? press, bool lift, bool focused) =>
        CustomPaint(
          painter: CardPainter(
            style,
            seed: seed,
            radius: radius,
            tint: tint == null || style.clear
                ? null
                : style.colors.noteFill(tint!),
            focused: focused,
            press: press,
            lift: lift,
          ),
          child: Padding(
            padding: padding,
            child: press == null
                ? child
                : PencilLiftChild(
                    press: press,
                    lift: lift,
                    child: child ?? const SizedBox(),
                  ),
          ),
        );
    Widget card = onTap == null
        ? piece(null, false, false)
        : PencilPressable(
            onTap: onTap,
            semanticLabel: semanticLabel,
            builder: (context, press, lift, focused) =>
                piece(press, lift, focused),
          );
    if (i != null) {
      card = Transform.rotate(
        angle: carriesText
            ? pencilTilt(i, _T.textCardTiltMin, _T.textCardTiltMax)
            : pencilTilt(i, _T.cardTiltMin, _T.cardTiltMax),
        child: card,
      );
    }
    return card;
  }
}

/// The button: a paper tag pulled out of a slot in the page, with a notch for
/// the thumb at its end and a flat shadow under it. [primary]: the main action,
/// a red wash hatched in a band at the edge. Not primary: any other action, in
/// white. With no [onPressed] it is off: flat paper with no line and no shadow.
///
/// In a question the red tag is the answer that loses nothing; the answer that
/// deletes, removes, replaces or cannot be undone is white.
///
/// A [glyph] goes before the label (the wishlist heart: outline when off,
/// filled when on). It is decoration: the label says what the button does.
class PencilButton extends StatelessWidget {
  const PencilButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = true,
    this.index = 0,
    this.glyph,
    this.maxLines = 2,
    this.glyphSize = _T.buttonGlyph,
    this.tight = false,
    this.stackGlyph = true,
    this.semanticLabel,
    this.focusNode,
  });

  final String label;

  /// What a screen reader says instead of [label].
  final String? semanticLabel;
  final FocusNode? focusNode;

  /// How many lines the label may wrap to before it is cut off: two, so large
  /// text does not hide what the button does. A button that says a whole
  /// sentence takes more; null never cuts. With large text there is no limit.
  final int? maxLines;
  final VoidCallback? onPressed;
  final bool primary;

  /// The size of [glyph].
  final double glyphSize;

  /// False keeps [glyph] beside the label with large text too, where height
  /// is what is short.
  final bool stackGlyph;

  /// Less room at the sides, for two buttons side by side.
  final bool tight;

  /// A pencil icon before the label, or null.
  final PencilGlyph? glyph;

  /// The place among its neighbours: seeds the cut, so two buttons side by
  /// side differ.
  final int index;

  TagLook get _look => onPressed == null
      ? TagLook.off
      : primary
      ? TagLook.main
      : TagLook.other;

  /// Whether the text is so large that the words get all the room: every
  /// line, narrow sides and the glyph above. Text a page holds back does not
  /// count.
  static bool isLarge(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1) * UiScale.factorOf(context) >=
      BookTokens.largeTextScale;

  /// The room at the two sides of the label: after the slot and before the
  /// notch. Large text takes the [tight] sides too.
  static EdgeInsets sides(BuildContext context, {bool tight = false}) =>
      tight || isLarge(context)
      ? const EdgeInsets.only(
          left: PencilPopUp.slotWidth + 6,
          right: PencilPopUp.tagNotch + AppSpacing.s,
        )
      : EdgeInsets.only(
          left: PencilPopUp.slotWidth + AppSpacing.l,
          right:
              PencilPopUp.tagNotch +
              AppSpacing.l -
              // The thick line of the Clear look needs air.
              (context.pencil.clear ? -1 : 2),
        );

  @override
  Widget build(BuildContext context) {
    final large = isLarge(context);
    // The Clear look never cuts a label: it takes one more line.
    final whole = large || context.pencil.clear;
    final color = TagButtonPainter.ink(context.pencil, _look);
    return PencilTagButton(
      look: _look,
      onPressed: onPressed,
      semanticLabel: semanticLabel,
      focusNode: focusNode,
      index: index,
      // Room for a second line inside the tag.
      padding:
          sides(context, tight: tight) +
          const EdgeInsets.fromLTRB(0, AppSpacing.s, 0, AppSpacing.s + 2),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: _withGlyph(
          glyph,
          glyphSize,
          color,
          disabled: onPressed == null,
          above: large && stackGlyph,
          gap: tight ? AppSpacing.xs : AppSpacing.xs + 2,
          Text(
            label,
            maxLines: whole ? null : maxLines,
            textAlign: TextAlign.center,
            // An ellipsis with no line limit would cut to one line.
            overflow: whole || maxLines == null ? null : TextOverflow.ellipsis,
            style: pencilLabelStyle(
              context,
              AppTextSizes.button,
              color,
              weight: AppFontWeights.title,
            ),
          ),
        ),
      ),
    );
  }
}

/// The tag of a [PencilButton] round any [child]: an action that needs more
/// than a label, such as a drawing with a title and a line. With a
/// [semanticLabel] it says that in place of the texts inside.
class PencilTagButton extends StatelessWidget {
  const PencilTagButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.look = TagLook.other,
    this.padding = EdgeInsets.zero,
    this.index = 0,
    this.semanticLabel,
    this.focusNode,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final TagLook look;
  final EdgeInsets padding;

  /// The place among its neighbours: seeds the cut.
  final int index;
  final String? semanticLabel;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => PencilPressable(
    onTap: onPressed,
    semanticLabel: semanticLabel,
    focusNode: focusNode,
    builder: (context, press, lift, focused) => ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: _T.buttonHeight,
        minWidth: AppSizes.tap * 2,
      ),
      child: CustomPaint(
        painter: TagButtonPainter(
          context.pencil,
          look: look,
          seed: 2 + pencilHash(index) % 8,
          focused: focused,
          press: press,
          lift: lift,
        ).tiered(context),
        child: PencilLiftChild(
          press: press,
          lift: lift,
          child: Padding(
            padding: padding,
            child: ExcludeSemantics(
              excluding: semanticLabel != null,
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
}

/// [label] after [glyph] (when there is one) in a row that does not grow
/// past its parent: the label ellipsizes, the glyph keeps its size. With
/// [above] the glyph stands over the label.
Widget _withGlyph(
  PencilGlyph? glyph,
  double size,
  Color ink,
  Widget label, {
  bool disabled = false,
  bool above = false,
  double gap = AppSpacing.xs + 2,
}) {
  final g = glyph;
  if (g == null) return label;
  final icon = PencilIcon(g, size: size, ink: ink, disabled: disabled);
  if (above) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        icon,
        const SizedBox(height: AppSpacing.xs),
        label,
      ],
    );
  }
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      icon,
      SizedBox(width: gap),
      Flexible(child: label),
    ],
  );
}

/// One choice of a group, or one filter: a straight paper tag. Not chosen, it
/// stands over a flat shadow like the buttons. Chosen, it is pressed into the
/// page in lavender with a check mark before the label, so the state does not
/// hang on colour. With no [onSelected] it is off: flat, no line, no shadow.
///
/// A [glyph] says what the choice is about (the wishlist heart); the check mark
/// takes its place when it is chosen.
class PencilChip extends StatelessWidget {
  const PencilChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.index = 0,
    this.glyph,
  });

  /// One line. A word wider than the page shrinks to fit: it is never cut.
  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;

  /// A pencil icon before the label while it is not chosen, or null.
  final PencilGlyph? glyph;

  /// The place in the chip row: seeds the cut.
  final int index;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final cb = onSelected;
    final look = cb == null
        ? TagLook.off
        : selected
        ? TagLook.chosen
        : TagLook.option;
    final color = TagButtonPainter.ink(style, look);
    final icon = selected
        ? const PencilRadioMark(selected: true, size: _T.chipMark, onTag: true)
        : glyph == null
        ? null
        : PencilIcon(
            glyph!,
            size: _T.chipGlyph,
            ink: color,
            disabled: cb == null,
          );
    return PencilPressable(
      onTap: cb == null ? null : () => cb(!selected),
      selected: selected,
      builder: (context, press, lift, focused) => ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: _T.chipHeight,
          minWidth: AppSizes.tap,
        ),
        child: CustomPaint(
          painter: TagButtonPainter(
            style,
            look: look,
            seed: 9 + pencilHash(index) % 8,
            focused: focused,
            press: press,
            lift: lift,
          ).tiered(context),
          child: PencilLiftChild(
            press: press,
            lift: lift,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                icon == null ? AppSpacing.m - 1 : AppSpacing.s,
                AppSpacing.xs,
                AppSpacing.m + 2,
                AppSpacing.xs + 3,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    icon,
                    const SizedBox(width: AppSpacing.xs),
                  ],
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: pencilLabelStyle(
                          context,
                          AppTextSizes.body,
                          color,
                        ),
                      ),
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

/// A text field: a real [TextField] on a paper strip with a pencil underline
/// and an optional icon at the start. The hint is a plain [Text] behind the
/// field while it is empty: Material's hint fades through an opacity layer.
/// The hint and the field share one semantics node, so a screen reader still
/// reads the hint.
class PencilTextField extends StatefulWidget {
  const PencilTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.hint,
    this.icon = PencilGlyph.search,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction,
    this.slip = false,
  });

  /// True for the white slip of the pop-up book: threaded through a slot
  /// line at each end (see [FieldPainter.slip]).
  final bool slip;

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hint;
  final PencilGlyph? icon;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;

  @override
  State<PencilTextField> createState() => _PencilTextFieldState();
}

class _PencilTextFieldState extends State<PencilTextField> {
  TextEditingController? _ownController;
  FocusNode? _ownFocus;

  TextEditingController get _controller =>
      widget.controller ?? (_ownController ??= TextEditingController());
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  @override
  void dispose() {
    _ownController?.dispose();
    _ownFocus?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final c = style.colors;
    final icon = widget.icon;
    final hint = widget.hint;
    final slipRoom = widget.slip ? PencilPopUp.slipSlot : 0.0;
    // At least fieldHeight; taller when large text needs it.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _T.fieldHeight),
      child: ListenableBuilder(
        listenable: _focus,
        builder: (context, child) => CustomPaint(
          painter: FieldPainter(
            style,
            focused: _focus.hasFocus,
            slip: widget.slip,
          ),
          child: child,
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            _T.fieldPadSide + slipRoom,
            0,
            _T.fieldPadSide + slipRoom,
            _T.fieldUnderline,
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                PencilIcon(icon),
                const SizedBox(width: _T.fieldIconGap),
              ],
              Expanded(
                child: MergeSemantics(
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      if (hint != null)
                        ListenableBuilder(
                          listenable: _controller,
                          builder: (context, _) => _controller.text.isEmpty
                              ? Text(
                                  hint,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: pencilLabelStyle(
                                    context,
                                    AppTextSizes.field,
                                    c.inkSoft,
                                    weight: AppFontWeights.body,
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      TextField(
                        controller: _controller,
                        focusNode: _focus,
                        onChanged: widget.onChanged,
                        onSubmitted: widget.onSubmitted,
                        textInputAction: widget.textInputAction,
                        style: pencilLabelStyle(
                          context,
                          AppTextSizes.field,
                          c.ink,
                          weight: AppFontWeights.body,
                        ),
                        cursorColor: c.ink,
                        // No hint here (see the class doc); padding so the
                        // field itself is a 48 dp tap target.
                        decoration: const InputDecoration(
                          isCollapsed: true,
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(
                            vertical: _T.fieldTextPad,
                          ),
                        ),
                      ),
                    ],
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

/// A round sticker button: a paper disc, outline only, 44 dp at least, with
/// a pencil [glyph] on it (or the lamp star when there is none).
class PencilStickerButton extends StatelessWidget {
  const PencilStickerButton({
    super.key,
    this.glyph,
    required this.label,
    required this.onPressed,
    this.size = AppSizes.tap,
    this.index = 0,
  }) : assert(size >= AppSizes.tap);

  final PencilGlyph? glyph;

  /// What a screen reader says.
  final String label;
  final VoidCallback? onPressed;
  final double size;

  /// The place among its neighbours: seeds the cut.
  final int index;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final g = glyph;
    return PencilPressable(
      onTap: onPressed,
      semanticLabel: label,
      builder: (context, press, lift, focused) => SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: DiscPainter(
            style,
            star: g == null,
            off: onPressed == null,
            seed: 3 + pencilHash(index) % 8,
            focused: focused,
            press: press,
            lift: lift,
          ).tiered(context),
          child: g == null
              ? null
              : PencilLiftChild(
                  press: press,
                  lift: lift,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 1),
                      child: PencilIcon(g, disabled: onPressed == null),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// A paper name tag hanging on one string from what is above it (a mug
/// card): tilted 2 to 4 degrees by [index], as wide as its text rounded up
/// to [PencilTokens.tagWidthBucket], so near names share one picture.
///
/// With [hanging] false it is information (a count, a state on a page): flat
/// paper with no string, no hole and no line round it, so it cannot be taken
/// for a button, tilted only 0.8 to 1.6 degrees.
///
/// With [maxLines] above 1 a long name wraps, at the one tag text size,
/// within the width the parent gives (less the tag's side padding), and the
/// tag grows in height. An ellipsis shows only after the last line.
class PencilTag extends StatelessWidget {
  const PencilTag({
    super.key,
    required this.label,
    this.index = 0,
    this.accent,
    this.hanging = true,
    this.maxLines = 1,
    this.textSize = AppTextSizes.tag,
  }) : assert(maxLines >= 1);

  final String label;
  final int index;

  /// The size of the words before the phone's text settings.
  final double textSize;

  /// A wash and edge hatch in this colour (a tag that marks a state). From
  /// `context.pencil.colors` (see [PencilMug]).
  final Color? accent;

  /// False for a label with no string and no hole.
  final bool hanging;

  /// The most lines the name may take (2 on the shelf).
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    if (maxLines == 1) return _tag(context, double.infinity);
    return LayoutBuilder(
      builder: (context, constraints) => _tag(context, constraints.maxWidth),
    );
  }

  Widget _tag(BuildContext context, double maxWidth) {
    final style = context.pencil;
    final tint = accent;
    final text = pencilLabelStyle(
      context,
      textSize,
      tint == null ? style.colors.ink : style.inkOnWash(tint, style.tagWash),
    );
    final scaler = MediaQuery.textScalerOf(context);
    final textMax = maxWidth.isFinite
        ? math.max(1.0, maxWidth - 2 * _T.tagSidePad)
        : double.infinity;
    final measured = _measureLabel(
      label,
      text,
      scaler,
      maxLines: maxLines,
      maxWidth: textMax,
    );
    const b = _T.tagWidthBucket;
    var w = ((measured.width + 2 * _T.tagSidePad) / b).ceil() * b;
    if (maxWidth.isFinite && w > maxWidth) w = maxWidth;
    final string = hanging ? _T.tagString : 0.0;
    final top = hanging ? TagPainter.textTop(false) : _T.labelTagPadTop;
    final h =
        string +
        math.max(
          hanging ? _T.tagBodyHeight : _T.labelTagBodyHeight,
          top + measured.height + (hanging ? 10 : _T.labelTagPadBottom),
        ) +
        3;
    return Transform.rotate(
      angle: hanging
          ? pencilTilt(index + 7, _T.tagTiltMin, _T.tagTiltMax)
          : pencilTilt(index + 7, _T.labelTagTiltMin, _T.labelTagTiltMax),
      alignment: hanging ? Alignment.topCenter : Alignment.center,
      child: SizedBox(
        width: w,
        height: h,
        child: CustomPaint(
          painter: TagPainter(
            style,
            seed: 31 + w ~/ b,
            accent: accent,
            hanging: hanging,
          ),
          child: Padding(
            padding: EdgeInsets.only(top: string + top, left: 4, right: 4),
            child: Align(
              alignment: Alignment.topCenter,
              child: maxLines == 1
                  ? Text(label, maxLines: 1, style: text)
                  : ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: textMax),
                      child: Text(
                        label,
                        maxLines: maxLines,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        textWidthBasis: TextWidthBasis.longestLine,
                        style: text,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The "x2" badge: a small lamp disc with an ink number, tilted 2.5 to 3
/// degrees by [index].
class PencilBadge extends StatelessWidget {
  const PencilBadge({super.key, required this.label, this.index = 0});

  /// The text on the badge, from `lib/strings.dart` (a number format).
  final String label;
  final int index;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    return Transform.rotate(
      angle: pencilTilt(index + 3, _T.badgeTiltMin, _T.badgeTiltMax),
      child: SizedBox.square(
        dimension: _T.badgeSize,
        child: CustomPaint(
          painter: BadgePainter(style),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(_T.labelLift),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: pencilLabelStyle(
                    context,
                    AppTextSizes.tag,
                    style.colors.inkFixed,
                    weight: AppFontWeights.title,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A shelf plank, as wide as it is given.
///
/// With [step] it is a V-fold step of the pop-up book instead ([StepPainter]):
/// a top face of [StepPainter.top] leaning back, a front lip of
/// [StepPainter.lip], nails; its height defaults to
/// [PencilPopUp.stepHeight]. It stands on its base: put it in a `StandUp`,
/// whose flat shadow follows the step's silhouette
/// ([PencilPiecePainter.silhouetteAt]).
class PencilPlank extends StatelessWidget implements PaperSilhouette {
  const PencilPlank({
    super.key,
    double? height,
    this.seed = 5,
    this.step = false,
  }) : height = height ?? (step ? PencilPopUp.stepHeight : _T.plankHeight);

  final double height;
  final int seed;

  /// True for the V-fold step.
  final bool step;

  PencilPiecePainter _painter(PencilStyle style) =>
      step ? StepPainter(style, seed: seed) : PlankPainter(style, seed: seed);

  @override
  Path? silhouetteFor(Size size, PencilStyle style) =>
      _painter(style).silhouetteAt(size);

  @override
  Widget build(BuildContext context) {
    PaperShadowCast.claim(context, this);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _painter(context.pencil).tiered(context)),
    );
  }
}

/// A placeholder mug, cut from coloured paper. Take palette colours from
/// `context.pencil.colors`, not `context.appColors`: the latter blends
/// through the 200 ms theme fade, and every blended colour is a new picture.
class PencilMug extends StatelessWidget implements PaperSilhouette {
  const PencilMug({
    super.key,
    required this.color,
    this.shape = PencilMugShape.straight,
    this.pattern = PencilMugPattern.plain,
    this.patternColor,
    this.semanticLabel,
    this.dieCut = false,
  });

  final Color color;
  final PencilMugShape shape;
  final PencilMugPattern pattern;

  /// True for the pop-up mug: a white paper margin, a tab and a slot line
  /// (see [MugPainter]). The mug then stands on the foot of its box.
  final bool dieCut;

  /// The second paper of a band or dots. Defaults to lamp, or cream on a
  /// lamp or heart mug.
  final Color? patternColor;
  final String? semanticLabel;

  MugPainter _painter(PencilStyle style) {
    final c = style.colors;
    return MugPainter(
      style,
      shape: shape,
      color: color,
      pattern: pattern,
      dieCut: dieCut,
      patternColor:
          patternColor ??
          (color == c.lamp || color == c.heart ? c.cream : c.lamp),
    );
  }

  /// The die-cut outline, tab included; none for a plain mug.
  @override
  Path? silhouetteFor(Size size, PencilStyle style) =>
      dieCut ? _painter(style).silhouetteAt(size) : null;

  @override
  Widget build(BuildContext context) {
    PaperShadowCast.claim(context, this);
    final paint = CustomPaint(
      painter: _painter(context.pencil).tiered(context),
    );
    final label = semanticLabel;
    if (label == null) return ExcludeSemantics(child: paint);
    return Semantics(label: label, image: true, child: paint);
  }
}

/// The small white print a mug photo sits on (owner decision D7): white
/// paper with a 3 dp border round [child], rounded 4, standing on a tab in a
/// slot like the die-cut [PencilMug]. [size] is the whole square, tab
/// included; [child] fills [photoRect]. Decoration for the picture only.
class PencilMugPrint extends StatelessWidget implements PaperSilhouette {
  const PencilMugPrint({super.key, required this.size, required this.child});

  final double size;
  final Widget child;

  /// Where the picture goes, in a print of [size].
  static Rect photoRect(double size) =>
      MugPrintPainter.photoRect(Size.square(size));

  @override
  Path? silhouetteFor(Size size, PencilStyle style) =>
      MugPrintPainter(style).silhouetteAt(size);

  @override
  Widget build(BuildContext context) {
    PaperShadowCast.claim(context, this);
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: MugPrintPainter(context.pencil).tiered(context),
        child: Stack(
          children: [
            Positioned.fromRect(
              rect: photoRect(size),
              // A hard edge: no anti-aliased clip on scrolling content.
              child: ClipRRect(
                borderRadius: const BorderRadius.all(Radius.circular(2)),
                clipBehavior: Clip.hardEdge,
                child: child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The page title for an app bar: a paper sign board hanging from two
/// strings (holes 22 dp in from each side), the title in Patrick Hand as
/// real text. From 28 dp up each word tilts and lifts a little, seeded by
/// the text, so a title stays put between runs and platforms. Long titles
/// wrap at word breaks. A header for screen readers.
///
/// The lettering is already large, so it grows with the system text size
/// only up to [PencilTokens.signMaxTextScale]: at 2.0 a long mug name would
/// make the sign taller than the screen. A title that would still take more
/// than [PencilTokens.signMaxLines] lines is set smaller (never under 20 dp)
/// until it fits. Screen readers get the full title.
class PencilSignTitle extends StatelessWidget {
  const PencilSignTitle(
    this.text, {
    super.key,
    this.stringLength = _T.signString,
    this.size = AppTextSizes.sign,
    this.joints = const [],
  }) : assert(size >= AppTextSizes.handMin, 'Hand lettering starts at 20 dp');

  final String text;
  final double stringLength;
  final double size;

  /// `Mug.nameJoints` when [text] is a mug's name.
  final List<String> joints;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    // The plain letters are wider than the hand: a little smaller, so a title
    // takes no more lines.
    final size = style.clear
        ? math.max(AppTextSizes.handMin, this.size * .88)
        : this.size;
    var base = Theme.of(context).textTheme.headlineSmall ?? const TextStyle();
    // As [Text] draws it with "bold text" on: the words are measured so.
    if (MediaQuery.boldTextOf(context)) {
      base = base.copyWith(fontWeight: FontWeight.bold);
    }
    final hand = PencilStyle.hand(base, size, style.colors.ink);
    final jitter = size >= _T.handJitterFrom && !style.clear;
    final words = text.split(' ').where((w) => w.isNotEmpty).toList();
    final seed = pencilHashText(text);
    // The size is set in the style and the text is not scaled again, so the
    // sign does not listen to every MediaQuery change (a keyboard frame).
    final finnish = L10n.language == 'fi';
    Widget word(int i, TextStyle lettering, double width) {
      // A word still too wide at the smallest size breaks with a hyphen. One
      // word alone is scaled down by its header instead: no width there.
      final shown = wholeText(
        words[i],
        style: lettering,
        scaler: TextScaler.noScaling,
        width: width,
        joints: joints,
        finnish: finnish,
      );
      final w = Text(
        shown,
        textAlign: TextAlign.center,
        style: lettering,
        textScaler: TextScaler.noScaling,
      );
      if (!jitter) return w;
      final h = pencilHash(seed + i);
      final rise = _T.glyphRise * ((h >> 4) % 3 - 1);
      return Transform.translate(
        offset: Offset(0, rise),
        child: Transform.rotate(
          angle: pencilTilt(seed + i, 0, _T.glyphTilt),
          child: w,
        ),
      );
    }

    const side = _T.signPadSide + _T.calmSide;
    final full = MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: _T.signMaxTextScale)
        .scale(size);
    return Semantics(
      header: true,
      label: text,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth - 2 * side;
          var f = fitSize(words, hand, size, full, width);
          // A little smaller still when that saves a line.
          if (style.clear && width.isFinite && words.isNotEmpty) {
            final least = math.max(AppTextSizes.handMin, f * .84);
            final lines = _lines(words, hand, f, width);
            if (_lines(words, hand, least, width) < lines) {
              while (_lines(words, hand, f, width) == lines) {
                f = math.max(least, f - .5);
              }
            }
          }
          final lettering = PencilStyle.hand(hand, f, style.colors.ink);
          return _board(
            style,
            words,
            (i) => word(i, lettering, width),
            f * 0.28,
            side,
          );
        },
      ),
    );
  }

  /// The font size of the sign for [words] in [width]: [full] (the size at
  /// the user's text scale) when it fits, else smaller until the title takes
  /// at most [PencilTokens.signMaxLines] lines and its widest word fits on
  /// one line (no break inside a word). It never goes below what the title
  /// gets at text scale 1.0 ([size]), so a larger text setting never makes
  /// the title smaller; that size in turn stops at 20 dp, where a very long
  /// word may still break.
  @visibleForTesting
  static double fitSize(
    List<String> words,
    TextStyle hand,
    double size,
    double full,
    double width,
  ) {
    if (!width.isFinite || words.isEmpty) return full;
    final floor = _shrink(words, hand, size, width, AppTextSizes.handMin);
    if (full <= floor) return full;
    return math.max(floor, _shrink(words, hand, full, width, floor));
  }

  /// How many lines [words] take at [size] in [width].
  static int _lines(
    List<String> words,
    TextStyle hand,
    double size,
    double width,
  ) {
    var n = 1;
    var x = 0.0;
    for (final word in words) {
      final w = _measureLabel(
        word,
        PencilStyle.hand(hand, size, hand.color!),
        TextScaler.noScaling,
      ).width;
      final add = (x == 0 ? 0 : size * 0.28) + w;
      // 1 dp spare for rounding.
      if (x > 0 && x + add > width - 1) {
        n++;
        x = w;
      } else {
        x += add;
      }
    }
    return n;
  }

  /// [full], or smaller in steps of 5 % down to [min], until [words] fit.
  static double _shrink(
    List<String> words,
    TextStyle hand,
    double full,
    double width,
    double min,
  ) {
    final ws = [
      for (final w in words)
        _measureLabel(
          w,
          PencilStyle.hand(hand, full, hand.color!),
          TextScaler.noScaling,
        ).width,
    ];
    final widest = ws.reduce(math.max);
    bool fits(double k) {
      // 1 dp spare: the measure at [full] scaled by k may round a hair under
      // the real width at the smaller size.
      if (widest * k > width - 1) return false;
      var n = 1;
      var x = 0.0;
      for (final w in ws) {
        final add = (x == 0 ? 0 : full * 0.28 * k) + w * k;
        if (x > 0 && x + add > width) {
          n++;
          x = w * k;
        } else {
          x += add;
        }
      }
      return n <= _T.signMaxLines;
    }

    final kMin = math.min(1.0, min / full);
    var k = 1.0;
    while (k > kMin && !fits(k)) {
      k = math.max(kMin, k - 0.05);
    }
    return full * k;
  }

  Widget _board(
    PencilStyle style,
    List<String> words,
    Widget Function(int) word,
    double gap,
    double side,
  ) => ConstrainedBox(
    constraints: const BoxConstraints(
      minWidth: 2 * TagPainter.signHoleIn + 2 * _T.calmSide + _T.signMinText,
    ),
    child: CustomPaint(
      painter: TagPainter(
        style,
        stringLength: stringLength,
        twoStrings: true,
        radius: _T.signRadius,
        seed: 21,
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          side,
          _T.signPadTop + stringLength + 3 + TagPainter.textTop(true),
          side,
          _T.signPadBottom + 3,
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: gap,
            children: [for (var i = 0; i < words.length; i++) word(i)],
          ),
        ),
      ),
    ),
  );
}

/// A section title on a page or a card (art pass, finding 5): Patrick Hand
/// 22 in ink ([PencilStyle.sectionTitle]), [AppSpacing.sectionAbove] above
/// (none when [first]) and [AppSpacing.sectionBelow] below. A header for
/// screen readers. Put it on paper or a card.
///
/// With [onScene] the title stands on a non-hanging paper tag, for a title
/// over the scene (art pass 2, N2): no text ever stands
/// straight on the scene. The tag is as wide as the title (rounded up to
/// [PencilTokens.tagWidthBucket]) and wraps a long title within its parent.
class PencilSectionTitle extends StatelessWidget {
  const PencilSectionTitle(
    this.text, {
    super.key,
    this.first = false,
    this.onScene = false,
  });

  final String text;

  /// True for the first thing on a card or page: no room above.
  final bool first;

  /// True to put the title on a tag (a title over a scene).
  final bool onScene;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final Widget title = onScene
        ? LayoutBuilder(
            builder: (context, constraints) =>
                _onTag(context, style, constraints.maxWidth),
          )
        : Text(text, style: style.sectionTitle);
    return Padding(
      padding: EdgeInsets.only(
        top: first ? 0 : AppSpacing.sectionAbove,
        bottom: AppSpacing.sectionBelow,
      ),
      child: Semantics(header: true, child: title),
    );
  }

  Widget _onTag(BuildContext context, PencilStyle style, double maxWidth) {
    final text = style.sectionTitle;
    const pad = _T.sectionTagPadSide;
    final textMax = maxWidth.isFinite
        ? math.max(1.0, maxWidth - 2 * pad)
        : double.infinity;
    final measured = _measureLabel(
      this.text,
      text,
      MediaQuery.textScalerOf(context),
      maxLines: _T.sectionTagMaxLines,
      maxWidth: textMax,
    );
    const b = _T.tagWidthBucket;
    var w = ((measured.width + 2 * pad) / b).ceil() * b;
    if (maxWidth.isFinite && w > maxWidth) w = maxWidth;
    final h =
        _T.sectionTagPadTop + measured.height + _T.sectionTagPadBottom + 3;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Transform.rotate(
        angle: pencilTilt(
          pencilHashText(this.text),
          _T.labelTagTiltMin,
          _T.labelTagTiltMax,
        ),
        child: SizedBox(
          width: w,
          height: h,
          child: CustomPaint(
            painter: TagPainter(style, seed: 41 + w ~/ b, hanging: false),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                pad - 4,
                _T.sectionTagPadTop,
                pad - 4,
                0,
              ),
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: Text(
                  this.text,
                  maxLines: _T.sectionTagMaxLines,
                  overflow: TextOverflow.ellipsis,
                  textWidthBasis: TextWidthBasis.longestLine,
                  style: text,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A photo cut out with scissors (art pass, decision D; experiment 06): the
/// [child] (an [Image], a scene thumbnail) is clipped with a hard edge to
/// the kit's scissor cut, laid on card paper with its own flat sliver, and
/// the pencil line drawn over the cut hides the aliased edge. No rounded
/// anti-aliased clip, no layer. Give it a fixed size; inside a card, inset
/// it by [PencilTokens.photoInset]. The plate cannot set how large its child
/// decodes: an [Image] child sets `cacheWidth` and `cacheHeight` to the
/// plate size times the device pixel ratio (AGENTS.md).
class PencilPhotoPlate extends StatelessWidget {
  const PencilPhotoPlate({super.key, required this.child, this.index = 0});

  final Widget child;

  /// Seeds the cut, so plates side by side differ.
  final int index;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final seed = 2 + pencilHash(index) % 4;
    return CustomPaint(
      painter: PhotoPlatePainter(style, seed: seed),
      foregroundPainter: PhotoLinePainter(style, seed: seed),
      child: ClipPath(
        clipper: _PlateClipper(seed),
        clipBehavior: Clip.hardEdge,
        child: child,
      ),
    );
  }
}

class _PlateClipper extends CustomClipper<Path> {
  const _PlateClipper(this.seed);

  final int seed;

  @override
  Path getClip(Size size) => polygonPath(photoPlatePoly(size, seed));

  @override
  bool shouldReclip(_PlateClipper oldClipper) => oldClipper.seed != seed;
}

/// The mark of a choice: an empty paper disc, or with [selected] the check mark
/// of a chosen chip (an ink disc with a tick; never red). Decoration only: the row it sits in
/// carries the selected state for screen readers.
class PencilRadioMark extends StatelessWidget {
  const PencilRadioMark({
    super.key,
    required this.selected,
    this.size = _T.radioSize,
    this.onTag = false,
  });

  final bool selected;
  final double size;

  /// On the filled tag of a chosen choice (the clear look turns it round).
  final bool onTag;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: RadioMarkPainter(
          context.pencil,
          selected: selected,
          onTag: onTag,
        ),
      ),
    ),
  );
}

/// A small drawn touch (style guide section 8): steam over a mug that was
/// just added, stars round a heart that has just filled, a sleepy mug on an
/// empty shelf: at most [PencilTokens.doodlesPerScreen] of these per screen,
/// and only where they mean something. The note doodles
/// ([PencilDoodle.note]) are labels of the settings notes, one per note, and
/// do not count against that limit. Each is a cached picture; decoration
/// only.
class PencilDoodle extends StatelessWidget {
  /// Two loose curls of steam, [PencilTokens.steamSize]. Put it just above
  /// the mug's mouth.
  const PencilDoodle.steam({super.key})
    : kind = PencilDoodleKind.steam,
      color = null;

  /// Three small lamp stars, [PencilTokens.starsSize].
  const PencilDoodle.stars({super.key})
    : kind = PencilDoodleKind.stars,
      color = null;

  /// A cut-paper mug asleep, [PencilTokens.sleepyMugSize]. [color] is the
  /// mug paper, from `context.pencil.colors` (lavender when null).
  const PencilDoodle.sleepyMug({super.key, this.color})
    : kind = PencilDoodleKind.sleepyFace;

  /// The tiny doodle by a settings note's title (style guide sections 8 and
  /// 12), [PencilTokens.noteDoodleSize]: one of [PencilDoodleKind.notes]
  /// (mountain for Look, box for Backup, cup for Collection, globe for
  /// Language, book for Catalog, frame for Pictures, flower for Say thanks,
  /// letter for About).
  PencilDoodle.note(this.kind, {super.key})
    : assert(PencilDoodleKind.notes.contains(kind), 'not a note doodle'),
      color = null;

  final PencilDoodleKind kind;
  final Color? color;

  static const PencilMugShape _sleepyShape = PencilMugShape.belly;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final face = CustomPaint(
      painter: DoodlePainter(
        style,
        kind: kind,
        mugShape: _sleepyShape,
      ).tiered(context),
    );
    return ExcludeSemantics(
      child: SizedBox.fromSize(
        size: switch (kind) {
          PencilDoodleKind.steam => _T.steamSize,
          PencilDoodleKind.stars => _T.starsSize,
          PencilDoodleKind.sleepyFace => _T.sleepyMugSize,
          PencilDoodleKind.mountain ||
          PencilDoodleKind.box ||
          PencilDoodleKind.cup ||
          PencilDoodleKind.globe ||
          PencilDoodleKind.book ||
          PencilDoodleKind.frame ||
          PencilDoodleKind.flower ||
          PencilDoodleKind.letter => _T.noteDoodleSize,
        },
        child: kind != PencilDoodleKind.sleepyFace
            ? face
            : Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fromRect(
                    rect: DoodlePainter.sleepyMugBox(_T.sleepyMugSize),
                    child: PencilMug(
                      color: color ?? style.colors.lavender,
                      shape: _sleepyShape,
                    ),
                  ),
                  face,
                ],
              ),
      ),
    );
  }
}
