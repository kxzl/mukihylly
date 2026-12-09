import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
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

final Map<(String, TextStyle, TextScaler), Size> _labelSizes = {};

/// The laid-out size of a one-line [label], remembered so a scrolling list
/// does not lay out the same name again (at most 512 kept).
Size _measureLabel(String label, TextStyle style, TextScaler scaler) =>
    _labelSizes[(label, style, scaler)] ??= () {
      if (_labelSizes.length >= 512) _labelSizes.clear();
      final tp = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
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
  }) : assert(
         onTap == null || semanticLabel != null,
         'A tappable PencilCard needs a semanticLabel',
       );

  final Widget? child;
  final EdgeInsetsGeometry padding;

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
class PencilButton extends StatelessWidget {
  const PencilButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = true,
    this.index = 0,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;

  /// The place among its neighbours: seeds the cut, so two buttons side by
  /// side differ.
  final int index;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final c = style.colors;
    final washed = primary && onPressed != null;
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
          painter: PillPainter(
            style,
            accent: washed ? c.primary : null,
            wash: style.primaryWash,
            seed: 2 + pencilHash(index) % 8,
            focused: focused,
            press: press,
            lift: lift,
          ),
          child: PencilLiftChild(
            press: press,
            lift: lift,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: _T.buttonBand + _T.calmSide + AppSpacing.m,
              ),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: _T.labelLift),
                  child: Text(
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
    );
  }
}

/// A filter chip: a small pill. Selected: a lavender wash hatched at the
/// edge and a pencil tick before the label. Unselected: paper only.
class PencilChip extends StatelessWidget {
  const PencilChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.index = 0,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;

  /// The place in the chip row: seeds the cut.
  final int index;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final c = style.colors;
    final cb = onSelected;
    return PencilPressable(
      onTap: cb == null ? null : () => cb(!selected),
      selected: selected,
      builder: (context, press, lift, focused) => ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: _T.chipHeight,
          minWidth: AppSizes.tap,
        ),
        child: CustomPaint(
          painter: PillPainter(
            style,
            accent: selected ? c.lavender : null,
            wash: style.chipWash,
            band: _T.chipBand,
            seed: 9 + pencilHash(index) % 8,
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
                  if (selected) ...[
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
  });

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
    // At least fieldHeight; taller when large text needs it.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _T.fieldHeight),
      child: ListenableBuilder(
        listenable: _focus,
        builder: (context, child) => CustomPaint(
          painter: FieldPainter(style, focused: _focus.hasFocus),
          child: child,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            _T.fieldPadSide,
            0,
            _T.fieldPadSide,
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
class PencilTag extends StatelessWidget {
  const PencilTag({
    super.key,
    required this.label,
    this.index = 0,
    this.accent,
  });

  final String label;
  final int index;

  /// A wash and edge hatch in this colour (a tag that marks a state). From
  /// `context.pencil.colors` (see [PencilMug]).
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final tint = accent;
    final text = pencilLabelStyle(
      context,
      AppTextSizes.tag,
      tint == null ? style.colors.ink : style.inkOnWash(tint, style.tagWash),
    );
    final scaler = MediaQuery.textScalerOf(context);
    final measured = _measureLabel(label, text, scaler);
    final textWidth = measured.width;
    final textHeight = measured.height;
    const b = _T.tagWidthBucket;
    final w = ((textWidth + 2 * _T.tagSidePad) / b).ceil() * b;
    final h =
        _T.tagString +
        math.max(
          _T.tagBodyHeight,
          TagPainter.textTop(false) + textHeight + 10,
        ) +
        3;
    return Transform.rotate(
      angle: pencilTilt(index + 7, _T.tagTiltMin, _T.tagTiltMax),
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: w,
        height: h,
        child: CustomPaint(
          painter: TagPainter(style, seed: 31 + w ~/ b, accent: accent),
          child: Padding(
            padding: EdgeInsets.only(
              top: _T.tagString + TagPainter.textTop(false),
              left: 4,
              right: 4,
            ),
            child: Align(
              alignment: Alignment.topCenter,
              child: Text(label, maxLines: 1, style: text),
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
class PencilPlank extends StatelessWidget {
  const PencilPlank({super.key, this.height = _T.plankHeight, this.seed = 5});

  final double height;
  final int seed;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(painter: PlankPainter(context.pencil, seed: seed)),
  );
}

/// A placeholder mug, cut from coloured paper. Take palette colours from
/// `context.pencil.colors`, not `context.appColors`: the latter blends
/// through the 200 ms theme fade, and every blended colour is a new picture.
class PencilMug extends StatelessWidget {
  const PencilMug({
    super.key,
    required this.color,
    this.shape = PencilMugShape.straight,
    this.pattern = PencilMugPattern.plain,
    this.patternColor,
    this.semanticLabel,
  });

  final Color color;
  final PencilMugShape shape;
  final PencilMugPattern pattern;

  /// The second paper of a band or dots. Defaults to lamp, or cream on a
  /// lamp or heart mug.
  final Color? patternColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final c = style.colors;
    final paint = CustomPaint(
      painter: MugPainter(
        style,
        shape: shape,
        color: color,
        pattern: pattern,
        patternColor:
            patternColor ??
            (color == c.lamp || color == c.heart ? c.cream : c.lamp),
      ),
    );
    final label = semanticLabel;
    if (label == null) return ExcludeSemantics(child: paint);
    return Semantics(label: label, image: true, child: paint);
  }
}

/// The page title for an app bar: a paper sign board hanging from two
/// strings (holes 22 dp in from each side), the title in Patrick Hand as
/// real text. From 28 dp up each word tilts and lifts a little, seeded by
/// the text, so a title stays put between runs and platforms. Long titles
/// wrap at word breaks. A header for screen readers.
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
    Widget word(int i) {
      final w = Text(words[i], style: hand);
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

    final scaler = MediaQuery.textScalerOf(context);
    final gap = scaler.scale(size) * 0.28;
    return Semantics(
      header: true,
      label: text,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth:
              2 * TagPainter.signHoleIn + 2 * _T.calmSide + _T.signMinText,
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
              _T.signPadSide + _T.calmSide,
              _T.signPadTop + stringLength + 3 + TagPainter.textTop(true),
              _T.signPadSide + _T.calmSide,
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
      ),
    );
  }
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
