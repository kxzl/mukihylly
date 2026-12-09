// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'app_motion.dart';

export 'app_motion.dart';

/// The Cottage palette, light and dark (style guide sections 2 and 3).
///
/// Widgets read it with `context.appColors` (or
/// `Theme.of(context).extension<AppColors>()`), never with a hex value. The
/// fields named `...Fixed` and the note tints are the same in both themes.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.paper,
    required this.card,
    required this.card2,
    required this.cover,
    required this.sceneFallback,
    required this.ink,
    required this.inkSoft,
    required this.inkDisabled,
    required this.line,
    required this.pencil,
    required this.inkFixed,
    required this.inkFixedSoft,
    required this.pencilFixed,
    required this.cream,
    required this.cottage,
    required this.spruce,
    required this.lavender,
    required this.lamp,
    required this.heart,
    required this.plank,
    required this.plankEdge,
    required this.plankLine,
    required this.primary,
    required this.onPrimary,
    required this.tape,
    required this.outline,
    required this.tintLamp,
    required this.tintLavender,
    required this.tintSpruce,
    required this.tintHeart,
    required this.ruleLamp,
    required this.ruleLavender,
    required this.ruleSpruce,
    required this.ruleHeart,
    required this.danger,
    required this.onDanger,
    required this.dangerTint,
    required this.noteLamp,
    required this.noteLavender,
    required this.noteSpruce,
    required this.noteHeart,
    required this.noteInk,
    required this.noteInkSoft,
    required this.notePencil,
    required this.sceneDim,
    required this.paperEdge,
  });

  /// Page surface: cream paper, or night paper in dark.
  final Color paper;

  /// Cards, on lighter paper.
  final Color card;

  /// A second card tone, for the right half of a spread, steppers, containers.
  final Color card2;

  /// The inside cover behind the settings notes.
  final Color cover;

  /// Flat fill shown where a scene picture is missing.
  final Color sceneFallback;

  /// Text, pencil lines and icons.
  final Color ink;

  /// Secondary text.
  final Color inkSoft;

  /// Pencil glyphs of a disabled control (a stepper at its limit): the
  /// lavender pencil at 38 percent over paper, as a flat colour. WCAG exempts
  /// disabled controls from the 4.5:1 rule.
  final Color inkDisabled;

  /// Dashed rules and card borders.
  final Color line;

  /// Pencil outline of inputs and unselected pills.
  final Color pencil;

  /// Ink for things that are always light paper (stickers, notes).
  final Color inkFixed;

  /// Soft text on light paper that stays light in both themes.
  final Color inkFixedSoft;

  /// Pencil lines on notes.
  final Color pencilFixed;

  /// Light card paper, in both themes.
  final Color cream;

  /// Primary: owned, main buttons.
  final Color cottage;

  /// Success, "on the shelf".
  final Color spruce;

  /// Secondary, chips, sky.
  final Color lavender;

  /// Badges, stars, highlights.
  final Color lamp;

  /// Wishlist.
  final Color heart;

  /// Shelf wood.
  final Color plank;

  /// Dark edge of a plank.
  final Color plankEdge;

  /// Hatch lines on a plank.
  final Color plankLine;

  /// Button fill. The same in both themes: a lifted cottage drops the cream
  /// label under 4.5:1.
  final Color primary;

  /// Label on [primary].
  final Color onPrimary;

  /// Strip of tape on a sticky note.
  final Color tape;

  /// Sticker outline: white on light, cream on dark.
  // TODO(design): the white outline on cream cards is faint on light paper.
  // Check it on a real phone in sun.
  final Color outline;

  /// Sticky note tints for stickers and toasts. These stay light in dark mode,
  /// with fixed dark ink. Settings notes use the `note*` colours below.
  final Color tintLamp;
  final Color tintLavender;
  final Color tintSpruce;
  final Color tintHeart;

  /// Ruled lines on the matching note tint.
  final Color ruleLamp;
  final Color ruleLavender;
  final Color ruleSpruce;
  final Color ruleHeart;

  /// Error colour: the cottage red. On night paper it is lifted a little more
  /// than [cottage], so text in it and ink on it both stay at 4.5:1.
  final Color danger;

  /// Label on [danger].
  final Color onDanger;

  /// Error container.
  final Color dangerTint;

  /// Settings note fills. Light: the same pastels as the tints. Dark: the
  /// pastels dimmed, so the notes do not glow on the night cover.
  final Color noteLamp;
  final Color noteLavender;
  final Color noteSpruce;
  final Color noteHeart;

  /// Text on a settings note: dark ink on light notes, cream on dimmed notes.
  final Color noteInk;

  /// Soft text on a settings note.
  final Color noteInkSoft;

  /// Pencil lines on a settings note (segment borders).
  final Color notePencil;

  /// Flat colour laid over every scene picture. Clear in light, a dark veil in
  /// dark mode (owner decision Q25). A solid fill, never blur or Opacity.
  final Color sceneDim;

  /// The flat paper-edge sliver under a cut-out that is lifted off the page
  /// (style guide: under cream pieces by day, the night edge in dark mode).
  final Color paperEdge;

  /// How opaque a [plate] is.
  static const double plateAlpha = 0.88;

  /// The backing of text and controls that sit on a scene: card paper at 88
  /// percent, as a flat colour (not an `Opacity` widget). It reads as a
  /// paper cut-out and keeps the text above 4.5:1 over any scene.
  Color get plate => card.withValues(alpha: plateAlpha);

  /// Fully transparent, for shadow and tint slots that must stay off.
  static const Color transparent = Color(0x00000000);

  /// 1/255 opaque: the glyph warm-up draws with it, so nothing can be seen.
  Color get faint => const Color(0x01000000);

  /// Mug colours, one per series, in the order of the series names.
  List<Color> get series => [pencil, cottage, spruce, lavender, lamp, heart];

  static const AppColors light = AppColors(
    paper: Color(0xFFF6F1E7),
    card: Color(0xFFFBF8F1),
    card2: Color(0xFFEEE7D6),
    cover: Color(0xFFE8DFCA),
    sceneFallback: Color(0xFFCFCDE3),
    ink: Color(0xFF2E2A3A),
    inkSoft: Color(0xFF5E586E),
    inkDisabled: Color(0xFFCEC9D4),
    line: Color(0xFFCFC6B2),
    pencil: Color(0xFF7A7390),
    inkFixed: Color(0xFF2E2A3A),
    inkFixedSoft: Color(0xFF5E586E),
    pencilFixed: Color(0xFF6F6985),
    cream: Color(0xFFFBF8F1),
    cottage: Color(0xFFB8473A),
    spruce: Color(0xFF3E6B4F),
    lavender: Color(0xFF8C88B5),
    lamp: Color(0xFFE8B04A),
    heart: Color(0xFFD9707A),
    plank: Color(0xFFA9774E),
    plankEdge: Color(0xFF7E5535),
    plankLine: Color(0xFF8F6338),
    primary: Color(0xFFB8473A),
    onPrimary: Color(0xFFFBF8F1),
    tape: Color(0xFFE8DDB9),
    outline: Color(0xFFFFFFFF),
    tintLamp: Color(0xFFF7E3A8),
    tintLavender: Color(0xFFDEDCEE),
    tintSpruce: Color(0xFFD5E4D6),
    tintHeart: Color(0xFFF5D4D6),
    ruleLamp: Color(0xFFD8C078),
    ruleLavender: Color(0xFFB8B5D4),
    ruleSpruce: Color(0xFFA6C0A9),
    ruleHeart: Color(0xFFE3A9AD),
    danger: Color(0xFFB8473A),
    onDanger: Color(0xFFFBF8F1),
    dangerTint: Color(0xFFF9DEDC),
    noteLamp: Color(0xFFF7E3A8),
    noteLavender: Color(0xFFDEDCEE),
    noteSpruce: Color(0xFFD5E4D6),
    noteHeart: Color(0xFFF5D4D6),
    noteInk: Color(0xFF2E2A3A),
    noteInkSoft: Color(0xFF5E586E),
    notePencil: Color(0xFF6F6985),
    sceneDim: Color(0x00000000),
    paperEdge: Color(0xFFE2D8C3),
  );

  /// Night paper. Accents are lifted about 10 percent.
  static const AppColors dark = AppColors(
    paper: Color(0xFF232838),
    card: Color(0xFF2E3448),
    card2: Color(0xFF3A4160),
    cover: Color(0xFF1B1F2D),
    sceneFallback: Color(0xFF343A55),
    ink: Color(0xFFF1EAD8),
    inkSoft: Color(0xFFBDB7AA),
    inkDisabled: Color(0xFF51536C),
    line: Color(0xFF4A5170),
    pencil: Color(0xFF8E96B5),
    inkFixed: Color(0xFF2E2A3A),
    inkFixedSoft: Color(0xFF5E586E),
    pencilFixed: Color(0xFF6F6985),
    cream: Color(0xFFFBF8F1),
    cottage: Color(0xFFC95446),
    spruce: Color(0xFF477B5B),
    lavender: Color(0xFF9C98C2),
    lamp: Color(0xFFECBB5F),
    heart: Color(0xFFE2858D),
    plank: Color(0xFFB8865C),
    plankEdge: Color(0xFF8C6341),
    plankLine: Color(0xFF9A6E44),
    primary: Color(0xFFB8473A),
    onPrimary: Color(0xFFFBF8F1),
    tape: Color(0xFF8A86AE),
    outline: Color(0xFFF1EAD8),
    tintLamp: Color(0xFFF7E3A8),
    tintLavender: Color(0xFFDEDCEE),
    tintSpruce: Color(0xFFD5E4D6),
    tintHeart: Color(0xFFF5D4D6),
    ruleLamp: Color(0xFFD8C078),
    ruleLavender: Color(0xFFB8B5D4),
    ruleSpruce: Color(0xFFA6C0A9),
    ruleHeart: Color(0xFFE3A9AD),
    danger: Color(0xFFE07A6C),
    onDanger: Color(0xFF2E2A3A),
    dangerTint: Color(0xFF5A2D33),
    noteLamp: Color(0xFF585029),
    noteLavender: Color(0xFF46446A),
    noteSpruce: Color(0xFF365541),
    noteHeart: Color(0xFF62424A),
    noteInk: Color(0xFFF1EAD8),
    noteInkSoft: Color(0xFFD3CCBC),
    notePencil: Color(0xFFA9A5C4),
    sceneDim: Color(0x66101420),
    paperEdge: Color(0xFF1B1F2B),
  );

  @override
  AppColors copyWith({
    Color? paper,
    Color? card,
    Color? card2,
    Color? cover,
    Color? sceneFallback,
    Color? ink,
    Color? inkSoft,
    Color? inkDisabled,
    Color? line,
    Color? pencil,
    Color? inkFixed,
    Color? inkFixedSoft,
    Color? pencilFixed,
    Color? cream,
    Color? cottage,
    Color? spruce,
    Color? lavender,
    Color? lamp,
    Color? heart,
    Color? plank,
    Color? plankEdge,
    Color? plankLine,
    Color? primary,
    Color? onPrimary,
    Color? tape,
    Color? outline,
    Color? tintLamp,
    Color? tintLavender,
    Color? tintSpruce,
    Color? tintHeart,
    Color? ruleLamp,
    Color? ruleLavender,
    Color? ruleSpruce,
    Color? ruleHeart,
    Color? danger,
    Color? onDanger,
    Color? dangerTint,
    Color? noteLamp,
    Color? noteLavender,
    Color? noteSpruce,
    Color? noteHeart,
    Color? noteInk,
    Color? noteInkSoft,
    Color? notePencil,
    Color? sceneDim,
    Color? paperEdge,
  }) {
    return AppColors(
      paper: paper ?? this.paper,
      card: card ?? this.card,
      card2: card2 ?? this.card2,
      cover: cover ?? this.cover,
      sceneFallback: sceneFallback ?? this.sceneFallback,
      ink: ink ?? this.ink,
      inkSoft: inkSoft ?? this.inkSoft,
      inkDisabled: inkDisabled ?? this.inkDisabled,
      line: line ?? this.line,
      pencil: pencil ?? this.pencil,
      inkFixed: inkFixed ?? this.inkFixed,
      inkFixedSoft: inkFixedSoft ?? this.inkFixedSoft,
      pencilFixed: pencilFixed ?? this.pencilFixed,
      cream: cream ?? this.cream,
      cottage: cottage ?? this.cottage,
      spruce: spruce ?? this.spruce,
      lavender: lavender ?? this.lavender,
      lamp: lamp ?? this.lamp,
      heart: heart ?? this.heart,
      plank: plank ?? this.plank,
      plankEdge: plankEdge ?? this.plankEdge,
      plankLine: plankLine ?? this.plankLine,
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      tape: tape ?? this.tape,
      outline: outline ?? this.outline,
      tintLamp: tintLamp ?? this.tintLamp,
      tintLavender: tintLavender ?? this.tintLavender,
      tintSpruce: tintSpruce ?? this.tintSpruce,
      tintHeart: tintHeart ?? this.tintHeart,
      ruleLamp: ruleLamp ?? this.ruleLamp,
      ruleLavender: ruleLavender ?? this.ruleLavender,
      ruleSpruce: ruleSpruce ?? this.ruleSpruce,
      ruleHeart: ruleHeart ?? this.ruleHeart,
      danger: danger ?? this.danger,
      onDanger: onDanger ?? this.onDanger,
      dangerTint: dangerTint ?? this.dangerTint,
      noteLamp: noteLamp ?? this.noteLamp,
      noteLavender: noteLavender ?? this.noteLavender,
      noteSpruce: noteSpruce ?? this.noteSpruce,
      noteHeart: noteHeart ?? this.noteHeart,
      noteInk: noteInk ?? this.noteInk,
      noteInkSoft: noteInkSoft ?? this.noteInkSoft,
      notePencil: notePencil ?? this.notePencil,
      sceneDim: sceneDim ?? this.sceneDim,
      paperEdge: paperEdge ?? this.paperEdge,
    );
  }

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      paper: mix(paper, other.paper),
      card: mix(card, other.card),
      card2: mix(card2, other.card2),
      cover: mix(cover, other.cover),
      sceneFallback: mix(sceneFallback, other.sceneFallback),
      ink: mix(ink, other.ink),
      inkSoft: mix(inkSoft, other.inkSoft),
      inkDisabled: mix(inkDisabled, other.inkDisabled),
      line: mix(line, other.line),
      pencil: mix(pencil, other.pencil),
      inkFixed: mix(inkFixed, other.inkFixed),
      inkFixedSoft: mix(inkFixedSoft, other.inkFixedSoft),
      pencilFixed: mix(pencilFixed, other.pencilFixed),
      cream: mix(cream, other.cream),
      cottage: mix(cottage, other.cottage),
      spruce: mix(spruce, other.spruce),
      lavender: mix(lavender, other.lavender),
      lamp: mix(lamp, other.lamp),
      heart: mix(heart, other.heart),
      plank: mix(plank, other.plank),
      plankEdge: mix(plankEdge, other.plankEdge),
      plankLine: mix(plankLine, other.plankLine),
      primary: mix(primary, other.primary),
      onPrimary: mix(onPrimary, other.onPrimary),
      tape: mix(tape, other.tape),
      outline: mix(outline, other.outline),
      tintLamp: mix(tintLamp, other.tintLamp),
      tintLavender: mix(tintLavender, other.tintLavender),
      tintSpruce: mix(tintSpruce, other.tintSpruce),
      tintHeart: mix(tintHeart, other.tintHeart),
      ruleLamp: mix(ruleLamp, other.ruleLamp),
      ruleLavender: mix(ruleLavender, other.ruleLavender),
      ruleSpruce: mix(ruleSpruce, other.ruleSpruce),
      ruleHeart: mix(ruleHeart, other.ruleHeart),
      danger: mix(danger, other.danger),
      onDanger: mix(onDanger, other.onDanger),
      dangerTint: mix(dangerTint, other.dangerTint),
      noteLamp: mix(noteLamp, other.noteLamp),
      noteLavender: mix(noteLavender, other.noteLavender),
      noteSpruce: mix(noteSpruce, other.noteSpruce),
      noteHeart: mix(noteHeart, other.noteHeart),
      noteInk: mix(noteInk, other.noteInk),
      noteInkSoft: mix(noteInkSoft, other.noteInkSoft),
      notePencil: mix(notePencil, other.notePencil),
      sceneDim: mix(sceneDim, other.sceneDim),
      paperEdge: mix(paperEdge, other.paperEdge),
    );
  }
}

/// Three flat colours that stand in for a scene picture until the scene art is
/// bundled: the sky, the ground and one accent (sun, moon, pond or rock).
@immutable
class ScenePalette {
  const ScenePalette(this.sky, this.ground, this.accent);

  final Color sky;
  final Color ground;
  final Color accent;
}

/// The flat preview colours of each scene, by scene id. Pencil scenes are soft
/// and pale, ink scenes are inky and darker.
abstract final class ScenePalettes {
  static const ScenePalette fallback = ScenePalette(
    Color(0xFFCFCDE3),
    Color(0xFFB8B5D4),
    Color(0xFFFBF8F1),
  );

  static const Map<String, ScenePalette> byId = {
    'pencil-snowy-pond': ScenePalette(
      Color(0xFFCFD8EA),
      Color(0xFFF1F3F8),
      Color(0xFF8FB3D9),
    ),
    'pencil-meadow-day': ScenePalette(
      Color(0xFFBFDDF0),
      Color(0xFF9CC48A),
      Color(0xFFF1D56B),
    ),
    'pencil-sea-rocks': ScenePalette(
      Color(0xFFD8E4EA),
      Color(0xFF7FA3B5),
      Color(0xFF8C8A8F),
    ),
    'ink-spruce-wood': ScenePalette(
      Color(0xFFE6E0CE),
      Color(0xFF3E5A4A),
      Color(0xFF2C3E36),
    ),
    'ink-sea-rocks': ScenePalette(
      Color(0xFFE3E0D6),
      Color(0xFF4B6275),
      Color(0xFF2F3744),
    ),
    'ink-meadow-day': ScenePalette(
      Color(0xFFEDE6CF),
      Color(0xFF6E8C5A),
      Color(0xFF2F3A2B),
    ),
    'ink-starry-verandah': ScenePalette(
      Color(0xFF2B3050),
      Color(0xFF4A3F36),
      Color(0xFFF1D56B),
    ),
    'ink-northern-lights': ScenePalette(
      Color(0xFF1F2A44),
      Color(0xFF2F4F4A),
      Color(0xFF7FD6A8),
    ),
  };

  /// The palette of scene [id], or [fallback].
  static ScenePalette of(String id) => byId[id] ?? fallback;
}

/// Text sizes in logical pixels (style guide section 5, prototype `--font-*`).
abstract final class AppTextSizes {
  static const double caption = 12;
  static const double bodySmall = 14;
  static const double body = 15;

  /// Hand-lettered text starts at 20 (style guide section 6).
  static const double title = 20;
  static const double headline = 24;

  /// Big numbers on the overview (the guide says 40 and up).
  static const double display = 44;

  /// The one wide overview number.
  static const double displayLarge = 52;
}

/// The bundled font families (`assets/fonts`, `pubspec.yaml`), by owner
/// decision 2026-12-09. Only this file names them: widgets read the theme.
abstract final class AppFonts {
  /// Titles, the page tag and the big numbers (style guide section 6). Patrick
  /// Hand has one weight, so its styles ask for [AppFontWeights.hand].
  static const String hand = 'PatrickHand';

  /// Body, labels and mug names. One variable font, wght 400 to 800.
  static const String body = 'Nunito';
}

/// Font weights (style guide section 5): titles 800, labels and numbers 700,
/// body 600. The weights belong to Nunito; Patrick Hand has only [hand].
abstract final class AppFontWeights {
  static const FontWeight title = FontWeight.w800;
  static const FontWeight label = FontWeight.w700;
  static const FontWeight body = FontWeight.w600;

  /// The one weight of Patrick Hand. Asking for more would have the engine
  /// smear the glyphs to fake a bold.
  static const FontWeight hand = FontWeight.w400;
}

/// Gaps and paddings.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double s = 8;
  static const double sm = 12;
  static const double m = 16;
  static const double l = 24;
  static const double xl = 32;
}

/// Sizes of things that must be big enough to tap.
abstract final class AppSizes {
  /// Minimum tap target (buttons, round icon stickers).
  static const double tap = 44;

  /// Width of the thin line on the free edge of a turning page. A solid line,
  /// no shadow.
  static const double pageEdgeLine = 2;

  /// Line width of the mug outline on the capture screen.
  static const double outlineStroke = 4;

  /// Diameter of the round shutter button.
  static const double shutter = 72;
}

/// Corner radii (style guide section 4, prototype `--radius-*`).
abstract final class AppRadii {
  /// Sticky notes: near-square.
  static const double note = 4;

  /// The small paper name tag under a mug.
  static const double tag = 3;
  static const double s = 10;
  static const double m = 14;

  /// Cards and number stickers (guide: 16 to 22).
  static const double card = 20;

  /// Full pill, for buttons and chips.
  static const double pill = 999;
}

/// Sticker and sticky-note shape tokens (style guide section 4).
///
/// Pop-up things are stickers: a coloured fill with a thick outline, white on
/// light (3 dp) and cream on dark (2 dp). There are no shadows, gradients or
/// blur: depth comes from the outline and from overlap.
@immutable
class AppSticker extends ThemeExtension<AppSticker> {
  const AppSticker({required this.outlineColor, required this.outlineWidth});

  /// Thick white outline, 3 dp.
  static const AppSticker light = AppSticker(
    outlineColor: Color(0xFFFFFFFF),
    outlineWidth: 3,
  );

  /// Cream outline, 2 dp.
  static const AppSticker dark = AppSticker(
    outlineColor: Color(0xFFF1EAD8),
    outlineWidth: 2,
  );

  final Color outlineColor;
  final double outlineWidth;

  /// Elevation of every sticker, card and note: always flat.
  static const double elevation = 0;

  /// A sticky note is set at a fixed tilt of at most this many degrees.
  static const double maxTiltDegrees = 2;

  // TODO(design): round paper stickers sit behind the app bar icons so they
  // stay readable over scene art. Check them on the ink scenes and in dark mode.
  /// Diameter of a round icon sticker.
  static const double iconStickerSize = AppSizes.tap;

  static const BorderRadius cardRadius = BorderRadius.all(
    Radius.circular(AppRadii.card),
  );
  static const BorderRadius noteRadius = BorderRadius.all(
    Radius.circular(AppRadii.note),
  );
  static const BorderRadius tagRadius = BorderRadius.all(
    Radius.circular(AppRadii.tag),
  );
  static const BorderRadius pillRadius = BorderRadius.all(
    Radius.circular(AppRadii.pill),
  );

  /// The thick outline of a sticker.
  BorderSide get outline =>
      BorderSide(color: outlineColor, width: outlineWidth);

  /// Card or number sticker: rounded, with the outline.
  ShapeBorder get cardShape =>
      RoundedRectangleBorder(borderRadius: cardRadius, side: outline);

  /// Button or chip sticker: a full pill with the outline.
  ShapeBorder get pillShape => StadiumBorder(side: outline);

  /// Sticky note: near-square, no outline.
  ShapeBorder get noteShape =>
      const RoundedRectangleBorder(borderRadius: noteRadius);

  /// A solid [color] fill in a rounded shape with the sticker outline.
  BoxDecoration decoration(Color color, {BorderRadius radius = cardRadius}) {
    return BoxDecoration(
      color: color,
      borderRadius: radius,
      border: Border.fromBorderSide(outline),
    );
  }

  /// Tilt of a sticky note in radians. [degrees] is clamped to
  /// +/- [maxTiltDegrees].
  static double tilt(double degrees) {
    final clamped = degrees.clamp(-maxTiltDegrees, maxTiltDegrees);
    return clamped * 3.141592653589793 / 180;
  }

  @override
  AppSticker copyWith({Color? outlineColor, double? outlineWidth}) {
    return AppSticker(
      outlineColor: outlineColor ?? this.outlineColor,
      outlineWidth: outlineWidth ?? this.outlineWidth,
    );
  }

  @override
  AppSticker lerp(AppSticker? other, double t) {
    if (other == null) return this;
    return AppSticker(
      outlineColor: Color.lerp(outlineColor, other.outlineColor, t)!,
      outlineWidth: outlineWidth + (other.outlineWidth - outlineWidth) * t,
    );
  }
}

/// Reads the app tokens from the theme.
///
/// `context.appColors.cottage`, `context.appSticker.cardShape`,
/// `context.appMotion.pageTurn`.
extension AppThemeContext on BuildContext {
  /// The Cottage palette for the current theme brightness.
  AppColors get appColors => Theme.of(this).extension<AppColors>()!;

  /// Sticker outline and shape tokens for the current theme brightness.
  AppSticker get appSticker => Theme.of(this).extension<AppSticker>()!;

  /// Motion tokens: the reduced set when the system asks for less motion.
  AppMotion get appMotion => AppMotion.of(this);
}

/// The flat theme: paper surface, Cottage palette, stickers, no shadows.
abstract final class AppTheme {
  static final ThemeData light = _build(Brightness.light);
  static final ThemeData dark = _build(Brightness.dark);

  static const double _flat = 0;
  static const WidgetStatePropertyAll<double> _flatButton =
      WidgetStatePropertyAll<double>(_flat);

  static ColorScheme _scheme(AppColors c, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    // Soft containers: light note tints on light paper, card tones on night.
    return ColorScheme(
      brightness: brightness,
      primary: c.primary,
      onPrimary: c.onPrimary,
      primaryContainer: isDark ? c.card2 : c.tintHeart,
      onPrimaryContainer: c.ink,
      secondary: c.lavender,
      onSecondary: c.inkFixed,
      secondaryContainer: isDark ? c.card2 : c.tintLavender,
      onSecondaryContainer: c.ink,
      tertiary: c.lamp,
      onTertiary: c.inkFixed,
      tertiaryContainer: isDark ? c.card2 : c.tintLamp,
      onTertiaryContainer: c.ink,
      error: c.danger,
      onError: c.onDanger,
      errorContainer: c.dangerTint,
      onErrorContainer: isDark ? c.ink : c.inkFixed,
      surface: c.paper,
      onSurface: c.ink,
      onSurfaceVariant: c.inkSoft,
      surfaceContainerLowest: c.card,
      surfaceContainerLow: c.card,
      surfaceContainer: c.card,
      surfaceContainerHigh: c.card2,
      surfaceContainerHighest: c.card2,
      outline: c.pencil,
      outlineVariant: c.line,
      inverseSurface: c.ink,
      onInverseSurface: c.paper,
      // The inverse surface is cream paper in dark, where lamp would vanish.
      inversePrimary: isDark ? c.inkFixedSoft : c.lamp,
      shadow: AppColors.transparent,
      surfaceTint: AppColors.transparent,
    );
  }

  static TextTheme _text(AppColors c) {
    // Hand-lettered: the big numbers, the headline and the page and note titles.
    TextStyle hand(double size, Color color, {double? height}) => TextStyle(
      fontFamily: AppFonts.hand,
      fontSize: size,
      fontWeight: AppFontWeights.hand,
      height: height,
      color: color,
    );
    TextStyle nunito(double size, FontWeight weight, Color color) => TextStyle(
      fontFamily: AppFonts.body,
      fontSize: size,
      fontWeight: weight,
      color: color,
    );
    return TextTheme(
      displayLarge: hand(AppTextSizes.displayLarge, c.ink, height: 1),
      displayMedium: hand(AppTextSizes.display, c.ink, height: 1),
      headlineMedium: nunito(
        AppTextSizes.headline,
        AppFontWeights.title,
        c.ink,
      ),
      headlineSmall: hand(AppTextSizes.headline, c.ink),
      titleLarge: hand(AppTextSizes.title, c.ink),
      titleMedium: nunito(AppTextSizes.body, AppFontWeights.title, c.ink),
      bodyLarge: nunito(AppTextSizes.body, AppFontWeights.body, c.ink),
      bodyMedium: nunito(AppTextSizes.bodySmall, AppFontWeights.body, c.ink),
      bodySmall: nunito(AppTextSizes.caption, AppFontWeights.body, c.inkSoft),
      labelLarge: nunito(AppTextSizes.bodySmall, AppFontWeights.label, c.ink),
      labelSmall: nunito(AppTextSizes.caption, AppFontWeights.label, c.ink),
    );
  }

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final c = isDark ? AppColors.dark : AppColors.light;
    final sticker = isDark ? AppSticker.dark : AppSticker.light;
    final text = _text(c);

    const padding = WidgetStatePropertyAll<EdgeInsetsGeometry>(
      EdgeInsets.symmetric(horizontal: AppSpacing.m),
    );
    const minSize = WidgetStatePropertyAll<Size>(Size(0, AppSizes.tap));
    // Main buttons are stickers: cottage fill, thick outline, full pill.
    final filled = ButtonStyle(
      elevation: _flatButton,
      backgroundColor: WidgetStatePropertyAll<Color>(c.primary),
      foregroundColor: WidgetStatePropertyAll<Color>(c.onPrimary),
      shape: WidgetStatePropertyAll<OutlinedBorder>(
        StadiumBorder(side: sticker.outline),
      ),
      padding: padding,
      minimumSize: minSize,
      textStyle: WidgetStatePropertyAll<TextStyle?>(
        text.labelLarge?.copyWith(fontWeight: AppFontWeights.title),
      ),
    );
    final outlined = ButtonStyle(
      elevation: _flatButton,
      foregroundColor: WidgetStatePropertyAll<Color>(c.ink),
      side: WidgetStatePropertyAll<BorderSide>(
        BorderSide(color: c.pencil, width: 2),
      ),
      shape: const WidgetStatePropertyAll<OutlinedBorder>(StadiumBorder()),
      padding: padding,
      minimumSize: minSize,
    );
    final plain = ButtonStyle(
      elevation: _flatButton,
      // Cottage red on night paper is under 4.5:1, so text buttons use ink.
      foregroundColor: WidgetStatePropertyAll<Color>(c.ink),
      shape: const WidgetStatePropertyAll<OutlinedBorder>(StadiumBorder()),
      padding: padding,
      minimumSize: minSize,
    );
    final popupShape = RoundedRectangleBorder(
      borderRadius: const BorderRadius.all(Radius.circular(AppRadii.s)),
      side: BorderSide(color: c.line),
    );

    return ThemeData(
      brightness: brightness,
      colorScheme: _scheme(c, brightness),
      // Slots the text theme leaves out (titleSmall, labelMedium) get Nunito.
      fontFamily: AppFonts.body,
      textTheme: text,
      scaffoldBackgroundColor: c.paper,
      canvasColor: c.paper,
      shadowColor: AppColors.transparent,
      extensions: <ThemeExtension<dynamic>>[c, sticker, AppMotion.standard],
      // A plain ripple: the Material 3 default on Android is a sparkle shader.
      splashFactory: InkRipple.splashFactory,
      appBarTheme: AppBarThemeData(
        backgroundColor: c.paper,
        foregroundColor: c.ink,
        elevation: _flat,
        scrolledUnderElevation: _flat,
        shadowColor: AppColors.transparent,
        surfaceTintColor: AppColors.transparent,
        titleTextStyle: text.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: c.card,
        elevation: _flat,
        shadowColor: AppColors.transparent,
        surfaceTintColor: AppColors.transparent,
        margin: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.s,
        ),
        shape: sticker.cardShape,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(style: filled),
      filledButtonTheme: FilledButtonThemeData(style: filled),
      outlinedButtonTheme: OutlinedButtonThemeData(style: outlined),
      textButtonTheme: TextButtonThemeData(style: plain),
      iconButtonTheme: const IconButtonThemeData(
        style: ButtonStyle(elevation: _flatButton),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.primary,
        foregroundColor: c.onPrimary,
        elevation: _flat,
        focusElevation: _flat,
        hoverElevation: _flat,
        highlightElevation: _flat,
        disabledElevation: _flat,
        shape: sticker.pillShape,
      ),
      chipTheme: ChipThemeData(
        elevation: _flat,
        pressElevation: _flat,
        backgroundColor: c.card,
        // Selected: lavender with fixed dark ink, in both themes (4.2:1 in
        // light, 5.1:1 in dark; the owner accepted 4.2 for these bold
        // labels). Lavender with cream text was 2.3:1 in the dark theme.
        selectedColor: c.lavender,
        labelStyle: text.labelLarge?.copyWith(
          color: WidgetStateColor.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) ? c.inkFixed : c.ink,
          ),
        ),
        shape: StadiumBorder(side: BorderSide(color: c.pencil, width: 2)),
      ),
      dialogTheme: DialogThemeData(
        elevation: _flat,
        backgroundColor: c.card,
        surfaceTintColor: AppColors.transparent,
        shape: sticker.cardShape,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        elevation: _flat,
        modalElevation: _flat,
        backgroundColor: c.card,
        surfaceTintColor: AppColors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadii.card),
          ),
        ),
      ),
      // A snack bar is a sticky note: lamp tint, fixed dark ink, near-square.
      snackBarTheme: SnackBarThemeData(
        elevation: _flat,
        backgroundColor: c.tintLamp,
        contentTextStyle: text.bodyLarge?.copyWith(color: c.inkFixed),
        actionTextColor: c.inkFixed,
        shape: sticker.noteShape,
      ),
      popupMenuTheme: PopupMenuThemeData(
        elevation: _flat,
        color: c.card,
        surfaceTintColor: AppColors.transparent,
        shape: popupShape,
      ),
    );
  }
}
