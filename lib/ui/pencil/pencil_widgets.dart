import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../book/paper_shadow.dart';
import '../icons/pencil_icons.dart';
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
            tint: tint == null ? null : style.colors.noteFill(tint!),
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

/// The button: one pill. Primary: a cottage wash (45 percent, 50 deeper at
/// night) hatched in a band at the edge, the label on the calm wash (ink by
/// day, cream at night). Secondary: paper with the pencil outline only.
///
/// A [glyph] goes before the label (the wishlist heart: outline when off,
/// filled when on). It is decoration: the label says what the button does.
///
/// With [pullTab] the button is a pull-tab of the pop-up book: a tab with an
/// arrow tip at its end and the slot it comes out of at its start. A primary
/// pull-tab stands up (wash, hatch, flat cast shadow); a secondary one, and a
/// disabled one, is printed on the page (dashed outline, no fill). In a
/// `StandUp` that casts its shadow ([PaperShadowCast]) the standing tab
/// leaves the shadow to the `StandUp`, which folds it with the tab.
class PencilButton extends StatelessWidget implements PaperSilhouette {
  const PencilButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = true,
    this.index = 0,
    this.glyph,
    this.pullTab = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;

  /// True for the pull-tab shape.
  final bool pullTab;

  /// A pencil icon before the label, or null.
  final PencilGlyph? glyph;

  /// The place among its neighbours: seeds the cut, so two buttons side by
  /// side differ.
  final int index;

  bool get _washed => primary && onPressed != null;

  PillPainter _painter(
    PencilStyle style, {
    required bool cast,
    bool focused = false,
    Animation<double>? press,
    bool lift = true,
  }) => PillPainter(
    style,
    accent: _washed ? style.colors.primary : null,
    wash: style.primaryWash,
    seed: 2 + pencilHash(index) % 8,
    focused: focused,
    pullTab: pullTab,
    printed: pullTab && !_washed,
    standing: pullTab && _washed && !cast,
    press: press,
    lift: lift,
  );

  /// The cut of the button (none while printed).
  @override
  Path? silhouetteFor(Size size, PencilStyle style) =>
      _painter(style, cast: true).silhouetteAt(size);

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final c = style.colors;
    final washed = _washed;
    final cast = PaperShadowCast.of(context);
    final color = onPressed == null
        ? c.inkSoft
        : (washed ? style.onPrimaryWash : c.ink);
    return PencilPressable(
      onTap: onPressed,
      builder: (context, press, lift, focused) => ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: _T.buttonHeight,
          minWidth: AppSizes.tap * 2,
        ),
        child: CustomPaint(
          painter: _painter(
            style,
            cast: cast,
            focused: focused,
            press: press,
            lift: lift,
          ),
          child: PencilLiftChild(
            press: press,
            lift: lift,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal:
                    _T.buttonBand +
                    _T.calmSide +
                    AppSpacing.m +
                    (pullTab ? PencilPopUp.slotWidth : 0),
              ),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: _T.labelLift),
                  child: _withGlyph(
                    glyph,
                    _T.buttonGlyph,
                    color,
                    disabled: onPressed == null,
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: pencilLabelStyle(
                        context,
                        AppTextSizes.button,
                        color,
                        weight: AppFontWeights.title,
                      ),
                    ),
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

/// [label] after [glyph] (when there is one) in a row that does not grow
/// past its parent: the label ellipsizes, the glyph keeps its size.
Widget _withGlyph(
  PencilGlyph? glyph,
  double size,
  Color ink,
  Widget label, {
  bool disabled = false,
}) {
  final g = glyph;
  if (g == null) return label;
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      PencilIcon(g, size: size, ink: ink, disabled: disabled),
      const SizedBox(width: AppSpacing.xs + 2),
      Flexible(child: label),
    ],
  );
}

/// A filter chip: a small pill. Selected: a lavender wash hatched at the
/// edge and a pencil tick before the label. Unselected: paper only. A
/// [glyph] takes the tick's place and shows in both states (the wishlist
/// chip: outline heart off, filled heart on).
///
/// On a note of the lavender tint the lavender wash would melt into the
/// note; pass another [selectedTint] there (art pass 3, finding 7).
///
/// A tab chip of the pop-up book: the selected chip stands up (wash, tick, a
/// flat cast shadow); the others are printed on the page (a dashed pencil
/// outline, no fill, no sliver). State shows by shape and shadow, not by
/// colour alone. In a `StandUp` that casts its shadow ([PaperShadowCast])
/// the chosen chip leaves the shadow to the `StandUp`.
class PencilChip extends StatelessWidget implements PaperSilhouette {
  const PencilChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.index = 0,
    this.glyph,
    this.selectedTint,
  });

  /// The wash of the selected chip, from `context.pencil.colors` (the
  /// snapped palette), or null for lavender. On a lavender note pass spruce
  /// (checked in `contrast_test.dart`); lamp is too light for the cream
  /// label at night.
  final Color? selectedTint;

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;

  /// A pencil icon before the label instead of the tick, or null.
  final PencilGlyph? glyph;

  /// The place in the chip row: seeds the cut.
  final int index;

  PillPainter _painter(
    PencilStyle style, {
    required bool cast,
    bool focused = false,
    Animation<double>? press,
    bool lift = true,
  }) => PillPainter(
    style,
    accent: selected ? (selectedTint ?? style.colors.lavender) : null,
    wash: style.chipWash,
    band: _T.chipBand,
    seed: 9 + pencilHash(index) % 8,
    focused: focused,
    printed: !selected,
    standing: selected && !cast,
    press: press,
    lift: lift,
  );

  /// The cut of the chosen chip (none while printed).
  @override
  Path? silhouetteFor(Size size, PencilStyle style) =>
      _painter(style, cast: true).silhouetteAt(size);

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final c = style.colors;
    final cb = onSelected;
    final cast = PaperShadowCast.of(context);
    return PencilPressable(
      onTap: cb == null ? null : () => cb(!selected),
      selected: selected,
      builder: (context, press, lift, focused) => ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: _T.chipHeight,
          minWidth: AppSizes.tap,
        ),
        child: CustomPaint(
          painter: _painter(
            style,
            cast: cast,
            focused: focused,
            press: press,
            lift: lift,
          ),
          child: PencilLiftChild(
            press: press,
            lift: lift,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                _T.chipBand + _T.calmSide + 4,
                0,
                _T.chipBand + _T.calmSide + 4,
                _T.labelLift,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (glyph != null) ...[
                    PencilIcon(
                      glyph!,
                      size: _T.chipGlyph,
                      ink: c.ink,
                      disabled: onSelected == null,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                  ] else if (selected) ...[
                    SizedBox.square(
                      dimension: _T.tickSize,
                      child: CustomPaint(painter: TickPainter(style)),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: pencilLabelStyle(
                        context,
                        AppTextSizes.body,
                        c.ink,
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

/// A switch: a paper track hatched spruce when on, a paper thumb that slides
/// in 150 ms (a transform; it jumps under reduced motion). [semanticLabel]
/// is what a screen reader says: the setting's name, usually the row text.
class PencilSwitch extends StatelessWidget {
  const PencilSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String semanticLabel;

  /// Thumb travel as a share of the thumb width.
  static const double _travel =
      (_T.switchWidth - 8 - _T.switchThumb) / _T.switchThumb;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final c = style.colors;
    final cb = onChanged;
    final motion = context.appMotion;
    return PencilPressable(
      onTap: cb == null ? null : () => cb(!value),
      toggled: value,
      button: false,
      semanticLabel: semanticLabel,
      builder: (context, press, lift, focused) => SizedBox(
        width: _T.switchWidth,
        height: math.max(_T.switchHeight, AppSizes.tap),
        child: Center(
          child: SizedBox(
            width: _T.switchWidth,
            height: _T.switchHeight,
            child: CustomPaint(
              painter: SwitchTrackPainter(
                style,
                on: value,
                accent: c.spruce,
                focused: focused,
                press: press,
                lift: lift,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedSlide(
                    offset: Offset(value ? _travel : 0, 0),
                    duration: motion.reduced ? Duration.zero : motion.fade,
                    curve: Curves.easeOut,
                    child: SizedBox.square(
                      dimension: _T.switchThumb,
                      child: CustomPaint(
                        painter: ThumbPainter(
                          style,
                          accent: value ? c.spruce : c.lavender,
                        ),
                      ),
                    ),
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
                PencilIcon(icon, size: _T.iconSize),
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
                        // field itself is a 44 dp tap target.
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
            seed: 3 + pencilHash(index) % 8,
            focused: focused,
            press: press,
            lift: lift,
          ),
          child: g == null
              ? null
              : PencilLiftChild(
                  press: press,
                  lift: lift,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 1),
                      child: PencilIcon(g, size: size * 0.55),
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
/// With [hanging] false it is a plain paper label with no string and no
/// hole (a count, a state on a page: something that does not hang from
/// anything), tilted only 0.8 to 1.6 degrees.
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
  }) : assert(maxLines >= 1);

  final String label;
  final int index;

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
      AppTextSizes.tag,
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
/// a top face of [PencilPopUp.stepTop] leaning back, a front lip of
/// [PencilPopUp.stepLip], nails; its height defaults to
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
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(painter: _painter(context.pencil)),
  );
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
    final paint = CustomPaint(painter: _painter(context.pencil));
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
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: MugPrintPainter(context.pencil),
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
  }) : assert(size >= AppTextSizes.title, 'Hand lettering starts at 20 dp');

  final String text;
  final double stringLength;
  final double size;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final base = Theme.of(context).textTheme.headlineSmall ?? const TextStyle();
    final hand = PencilStyle.hand(base, size, style.colors.ink);
    final jitter = size >= _T.handJitterFrom;
    final words = text.split(' ').where((w) => w.isNotEmpty).toList();
    final seed = pencilHashText(text);
    // The size is set in the style and the text is not scaled again, so the
    // sign does not listen to every MediaQuery change (a keyboard frame).
    Widget word(int i, TextStyle lettering) {
      final w = Text(
        words[i],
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
          final f = fitSize(words, hand, size, full, width);
          final lettering = PencilStyle.hand(hand, f, style.colors.ink);
          return _board(
            style,
            words,
            (i) => word(i, lettering),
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
    final floor = _shrink(words, hand, size, width, AppTextSizes.title);
    if (full <= floor) return full;
    return math.max(floor, _shrink(words, hand, full, width, floor));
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

/// One item of the nav strip.
@immutable
class PencilNavItem {
  const PencilNavItem(this.glyph, this.label);

  final PencilGlyph glyph;
  final String label;
}

/// The navigation: a short paper strip (about 290 dp) with a torn top edge,
/// floating above the bottom edge, pencil icons with labels. The selected
/// item sits on a lavender wash disc. With large text the strip grows (up to
/// 1.4 times as wide, as tall as it needs); a label that still does not fit
/// shrinks to fit, never clipped.
class PencilNavStrip extends StatelessWidget {
  const PencilNavStrip({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
  });

  final List<PencilNavItem> items;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final c = style.colors;
    final grow = MediaQuery.textScalerOf(context)
        .scale(1)
        .clamp(1.0, _T.navMaxGrow);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _T.navHeight),
      child: SizedBox(
        width: _T.navWidth * grow,
        child: CustomPaint(
          painter: NavStripPainter(style),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              _T.navPadSide,
              _T.navPadTop,
              _T.navPadSide,
              _T.navPadBottom,
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < items.length; i++)
                    Expanded(
                      child: PencilPressable(
                        onTap: () => onSelected(i),
                        selected: i == selected,
                        builder: (context, press, lift, focused) =>
                            PencilLiftChild(
                              press: press,
                              lift: lift,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SizedBox.square(
                                    dimension: _T.navMark,
                                    child: CustomPaint(
                                      painter: i == selected
                                          ? NavMarkPainter(style, seed: 8 + i)
                                          : null,
                                      child: Center(
                                        child: PencilIcon(
                                          items[i].glyph,
                                          size: _T.iconSize,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      items[i].label,
                                      maxLines: 1,
                                      style: pencilLabelStyle(
                                        context,
                                        AppTextSizes.caption,
                                        c.ink,
                                        weight: i == selected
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A section title on a page or a card (art pass, finding 5): Patrick Hand
/// 22 in ink ([PencilStyle.sectionTitle]), [AppSpacing.sectionAbove] above
/// (none when [first]) and [AppSpacing.sectionBelow] below. A header for
/// screen readers. Put it on paper or a card.
///
/// With [onScene] the title stands on a non-hanging paper tag, for a title
/// over the scene or a washed scene (art pass 2, N2): no text ever stands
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

/// The mark of a choice in a list (art pass, decision F): an empty paper
/// disc, or with [selected] a lavender wash disc with an ink tick (the
/// selected-chip look; never red). Decoration only: the row it sits in
/// carries the selected state for screen readers.
class PencilRadioMark extends StatelessWidget {
  const PencilRadioMark({
    super.key,
    required this.selected,
    this.size = _T.radioSize,
  });

  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: RadioMarkPainter(context.pencil, selected: selected),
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
      painter: DoodlePainter(style, kind: kind, mugShape: _sleepyShape),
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
