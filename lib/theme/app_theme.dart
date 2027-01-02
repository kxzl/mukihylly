import 'dart:math' as math;

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_motion.dart';

export 'app_motion.dart';

/// The paper of the light look, for a picture made without a theme (the shared
/// photo looks the same in both looks).
const Color lightPaper = Color(0xFFF6F1E7);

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

  /// Fully transparent, for shadow and tint slots that must stay off.
  static const Color transparent = Color(0x00000000);

  /// 1/255 opaque: the glyph warm-up draws with it, so nothing can be seen.
  Color get faint => const Color(0x01000000);

  /// Mug colours, one per series, in the order of the series names.
  List<Color> get series => [pencil, cottage, spruce, lavender, lamp, heart];

  /// The paper of a kit note or a tinted card in [tint]: the light pastel by
  /// day, the dimmed night version at night. Text on it is [noteInk].
  Color noteFill(PencilTint tint) => switch (tint) {
    PencilTint.lamp => noteLamp,
    PencilTint.lavender => noteLavender,
    PencilTint.spruce => noteSpruce,
    PencilTint.heart => noteHeart,
  };

  static const AppColors light = AppColors(
    paper: lightPaper,
    card: Color(0xFFFBF8F1),
    card2: Color(0xFFEEE7D6),
    cover: Color(0xFFE8DFCA),
    sceneFallback: Color(0xFFCFCDE3),
    ink: Color(0xFF2E2A3A),
    inkSoft: Color(0xFF5E586E),
    inkDisabled: Color(0xFF9A94A6),
    line: Color(0xFFCFC6B2),
    pencil: Color(0xFF7A7390),
    inkFixed: Color(0xFF262234),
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
    noteInk: Color(0xFF262234),
    noteInkSoft: Color(0xFF5E586E),
    notePencil: Color(0xFF6F6985),
    sceneDim: Color(0x00000000),
    paperEdge: Color(0xFFE2D8C3),
  );

  /// The warm evening (owner, 2026-12-21): plum paper under a lamp
  /// (`LampTokens`), cream text, accents lifted so each one is at least 3:1
  /// on every step of the paper.
  static const AppColors dark = AppColors(
    paper: Color(0xFF2A2732),
    card: Color(0xFF3B343B),
    card2: Color(0xFF4A4149),
    cover: Color(0xFF221F29),
    sceneFallback: Color(0xFF3A3448),
    ink: Color(0xFFF3E7CF),
    inkSoft: Color(0xFFCDBEAB),
    inkDisabled: Color(0xFF81747F),
    line: Color(0xFF5A505A),
    pencil: Color(0xFFA8979F),
    inkFixed: Color(0xFF2E2A33),
    inkFixedSoft: Color(0xFF5E586E),
    pencilFixed: Color(0xFF6F6985),
    cream: Color(0xFFFBF8F1),
    cottage: Color(0xFFD06556),
    spruce: Color(0xFF8BA57D),
    lavender: Color(0xFFA49ABB),
    lamp: Color(0xFFE8B45C),
    heart: Color(0xFFDF8A85),
    // About 25 percent darker than the day wood: at full day strength the
    // plank was the brightest thing on the night page (art pass, finding 13).
    plank: Color(0xFF8A6445),
    plankEdge: Color(0xFF694A31),
    plankLine: Color(0xFF735233),
    // Rowan: "do this". Cream on it is 5.4:1.
    primary: Color(0xFFA64A40),
    onPrimary: Color(0xFFFBF8F1),
    tape: Color(0xFF8F86AE),
    outline: Color(0xFFF3E7CF),
    tintLamp: Color(0xFFF7E3A8),
    tintLavender: Color(0xFFDEDCEE),
    tintSpruce: Color(0xFFD5E4D6),
    tintHeart: Color(0xFFF5D4D6),
    ruleLamp: Color(0xFFD8C078),
    ruleLavender: Color(0xFFB8B5D4),
    ruleSpruce: Color(0xFFA6C0A9),
    ruleHeart: Color(0xFFE3A9AD),
    danger: Color(0xFFF29C8C),
    onDanger: Color(0xFF2E2A33),
    dangerTint: Color(0xFF5C2E31),
    // Settings notes: warm dimmed tints that sit on the plum paper.
    noteLamp: Color(0xFF5E4417),
    noteLavender: Color(0xFF484060),
    noteSpruce: Color(0xFF3B503F),
    noteHeart: Color(0xFF61404A),
    noteInk: Color(0xFFF3E7CF),
    noteInkSoft: Color(0xFFD8CBB8),
    notePencil: Color(0xFFB5A8BC),
    sceneDim: Color(0x661C1420),
    paperEdge: Color(0xFF1D1A23),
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

/// Tokens of the Home book pages (Shelf, Not yet owned, tabs): package C
/// edits only this class.
abstract final class HomeBookTokens {
  /// Mugs on one step on a phone. Wider pages fit more
  /// ([shelfTargetCell]).
  static const int shelfPhoneColumns = 3;

  /// Below this page width a step holds [shelfPhoneColumns] mugs.
  static const double shelfPhoneWidth = 600;
  static const double shelfTargetCell = 160;

  /// The same on a large screen (an unfolded phone, a tablet): five mugs at
  /// 673 dp, six at 841 (owner decision, 2026-12-24). A phone on its side
  /// keeps [shelfTargetCell].
  static const double shelfLargeCell = 130;

  /// A screen is large from this shortest side on, in dp of the screen (not
  /// of the layout, which "Text and button size" makes smaller).
  static const double shelfLargeSide = 600;

  /// Space between the mugs of one step.
  static const double shelfGap = 10;

  /// The biggest a shelf mug is drawn, and the smallest.
  static const double shelfMugMax = 112;
  static const double shelfMugMin = 48;

  /// How far the foot of a die-cut mug stands above the bottom of the step
  /// it is slotted into (its slot line is in the step's top face).
  static const double stepFoot = 10;

  /// Air under a step and its printed names, before the next step.
  static const double shelfRowGap = 14;

  /// The ghost mug of the shelf (room for one more): its faint dotted
  /// outline, and the share of the cell it fills.
  static const double ghostAlpha = 0.55;
  static const double ghostScale = 0.82;

  /// The page of a series: how strong the picture of a missing mug is and the
  /// dashed line round it, and the size of the tick or heart on a mug.
  static const double missingPale = 0.42;
  static const double missingLine = 0.85;
  static const double seriesBadge = 28;

  /// The picture of a Not yet owned row, and the room its row needs round it.
  static const double missingMug = 72;
  static const double missingRowPad = 8;

  /// The dotted rule between Not yet owned rows: dot size and spacing.
  static const double ruleDot = 1.5;
  static const double ruleGap = 6;
  static const double ruleAlpha = 0.45;
}

/// The four note tints (style guide section 3): the paper of a `PencilNote`,
/// a tinted `PencilCard` and the sticky-note toast.
enum PencilTint { lamp, lavender, spruce, heart }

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
    'pencil-midsummer-night': ScenePalette(
      Color(0xFFDCD1DE),
      Color(0xFFB7C59A),
      Color(0xFFF0B45E),
    ),
    'pencil-bonfire-shore': ScenePalette(
      Color(0xFFD2C6E4),
      Color(0xFFA2B77E),
      Color(0xFFE8743C),
    ),
    'pencil-midsummer-meadow': ScenePalette(
      Color(0xFFD4C9D9),
      Color(0xFF9DB57A),
      Color(0xFFE8B04A),
    ),
    'pencil-harbour-morning': ScenePalette(
      Color(0xFFF1E7D0),
      Color(0xFFD5CAB7),
      Color(0xFFB8473A),
    ),
    'pencil-autumn-lake': ScenePalette(
      Color(0xFFEFDFCC),
      Color(0xFFCDBEA7),
      Color(0xFFE1A93F),
    ),
    'pencil-snowy-yard': ScenePalette(
      Color(0xFFE5DEE1),
      Color(0xFFC0BEBA),
      Color(0xFFB8473A),
    ),
    'pencil-blueberry-forest': ScenePalette(
      Color(0xFFEBE8D4),
      Color(0xFFB9C79F),
      Color(0xFF3E4A7A),
    ),
    'pencil-rainy-window': ScenePalette(
      Color(0xFFDBD9C5),
      Color(0xFFC7AA89),
      Color(0xFFD9707A),
    ),
    'pencil-kitchen-table': ScenePalette(
      Color(0xFFEEE3CB),
      Color(0xFFAFB1B6),
      Color(0xFFB8473A),
    ),
    'pencil-northern-lights': ScenePalette(
      Color(0xFFB9C6CD),
      Color(0xFFFBF7EE),
      Color(0xFFB4483C),
    ),
    'pencil-winter-village': ScenePalette(
      Color(0xFFB9C6CD),
      Color(0xFFFBF7EE),
      Color(0xFFA8443A),
    ),
    'pencil-starry-verandah': ScenePalette(
      Color(0xFFBFD2D0),
      Color(0xFFC09A74),
      Color(0xFFB4483C),
    ),
    'pencil-summer-verandah': ScenePalette(
      Color(0xFFE4E8E1),
      Color(0xFFBECCA5),
      Color(0xFFC8443A),
    ),
    'pencil-bookshop-window': ScenePalette(
      Color(0xFFD8D3D8),
      Color(0xFFECE9E4),
      Color(0xFFB8473A),
    ),
    'pencil-foggy-skerries': ScenePalette(
      Color(0xFFEBE6DF),
      Color(0xFFCBC6BE),
      Color(0xFFB8473A),
    ),
    'pencil-wood-anemones': ScenePalette(
      Color(0xFFE8EBDF),
      Color(0xFFC4D1A7),
      Color(0xFFE8C94A),
    ),
    'pencil-apple-harvest': ScenePalette(
      Color(0xFFE8E5D7),
      Color(0xFFC8CCA8),
      Color(0xFFC8443A),
    ),
    'pencil-blue-hour-ski': ScenePalette(
      Color(0xFFB6B6D2),
      Color(0xFFEEEAE9),
      Color(0xFFC8443A),
    ),
    'pencil-sauna-jetty': ScenePalette(
      Color(0xFFF0D3C0),
      Color(0xFFABA193),
      Color(0xFFF2A65A),
    ),
    'pencil-advent-window': ScenePalette(
      Color(0xFFE9DCCC),
      Color(0xFFC7AA89),
      Color(0xFFE8B04A),
    ),
  };

  /// The palette of scene [id], or [fallback].
  static ScenePalette of(String id) => byId[id] ?? fallback;
}

/// Text sizes in logical pixels (style guide section 5, prototype `--font-*`).
///
/// Large by default, for older eyes (owner request 2026-12-19): body text 17
/// to 18 sp, nothing under 14 sp. That is above Material's 14 to 16 sp body
/// and Apple's 17 pt body. The "Text and button size" setting multiplies all
/// of this (`UiScale`).
abstract final class AppTextSizes {
  /// The smallest text there is: captions, tab labels, name tags.
  static const double caption = 14;

  /// A word on a button-like piece: tabs, the ribbon, the Back corner.
  static const double word = 16;
  static const double bodySmall = 16;
  static const double body = 17;
  static const double bodyLarge = 18;

  /// Pencil kit labels: field text, button labels, name tags.
  static const double field = 17;
  static const double button = 19;
  static const double tag = 14;

  /// Hand-lettered text starts at 20 (style guide section 6). A sign title
  /// never shrinks below [handMin].
  static const double handMin = 20;
  static const double title = 22;

  /// A section title on a page or a card (`PencilStyle.sectionTitle`).
  static const double section = 24;
  static const double headline = 26;

  /// The hand-lettered page title on the sign board (jittered from 28).
  static const double sign = 32;

  /// Big numbers on the overview (the guide says 40 and up).
  static const double display = 44;

  /// The one wide overview number.
  static const double displayLarge = 52;
}

/// Icon sizes in logical pixels, three only: an icon is one of these.
abstract final class AppIconSizes {
  /// Beside text in a chip, a button or a row.
  static const double small = 24;

  /// An icon you tap by itself.
  static const double medium = 32;

  /// In dialogs and pictures.
  static const double large = 48;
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

  /// Room above and below a section title (`PencilSectionTitle`).
  static const double sectionAbove = l;
  static const double sectionBelow = s;
}

/// Sizes of things that must be big enough to tap.
abstract final class AppSizes {
  /// Minimum tap target (buttons, round icon stickers).
  static const double tap = 48;

  /// Width of the thin line on the free edge of a turning page. A solid line,
  /// no shadow.
  static const double pageEdgeLine = 2;

  /// Line width of the mug outline on the capture screen.
  static const double outlineStroke = 4;

  /// Diameter of the round shutter button.
  static const double shutter = 80;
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

/// Tokens of the Mug detail spread and Overview: package D edits only this
/// class.
abstract final class DetailBookTokens {
  /// Side of the big mug on the Mug spread, and of the Hero the shelf card
  /// flies into. Smaller when the stage over the crease is short.
  static const double mugSize = 200;

  /// The smallest the mug is made to stay clear of a tall title sign.
  static const double mugMinSize = 80;

  /// The room the stage keeps clear above the big mug for its steam.
  static const double steamRoom = 36;

  /// The frame trees on the Mug spread: tallest height.
  static const double treeMaxHeight = 300;

  /// The price tag that stands beside the worth on the Overview.
  static const Size priceTag = Size(52, 68);

  /// Alpha of the pencil rule between printed rows (a flat 1 dp line).
  static const double ruleAlpha = 0.45;

  /// The air above and below a printed row, around its rule.
  static const double rowAir = AppSpacing.xs;

  /// The side of the dot before a retired mug's year.
  static const double retiredDot = 10;

  /// The least height of the "I have this mug" button.
  static const double mainButton = 64;

  /// The minus and plus of "How many" (the icon is the sticker button's).
  static const double stepper = 56;

  /// The tick before "You have this mug".
  static const double tick = 36;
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
    outlineColor: Color(0xFFF3E7CF),
    outlineWidth: 2,
  );

  final Color outlineColor;
  final double outlineWidth;

  /// Elevation of every sticker, card and note: always flat.
  static const double elevation = 0;

  /// A sticky note is set at a fixed tilt of at most this many degrees.
  static const double maxTiltDegrees = 2;

  static const BorderRadius cardRadius = BorderRadius.all(
    Radius.circular(AppRadii.card),
  );
  static const BorderRadius noteRadius = BorderRadius.all(
    Radius.circular(AppRadii.note),
  );
  static const BorderRadius tagRadius = BorderRadius.all(
    Radius.circular(AppRadii.tag),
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
  static final ThemeData light = _build(PencilStyle.light);
  static final ThemeData dark = _build(PencilStyle.dark);

  /// The Clear look: high contrast and plain letters.
  static final ThemeData clearLight = _build(PencilStyle.clearLight);
  static final ThemeData clearDark = _build(PencilStyle.clearDark);

  static const double _flat = 0;
  static const WidgetStatePropertyAll<double> _flatButton =
      WidgetStatePropertyAll<double>(_flat);

  static ColorScheme _scheme(
    AppColors c,
    Brightness brightness, {
    required bool clear,
  }) {
    final isDark = brightness == Brightness.dark;
    // Soft containers: light note tints on light paper, card tones on night.
    return ColorScheme(
      brightness: brightness,
      primary: c.primary,
      onPrimary: c.onPrimary,
      primaryContainer: isDark ? c.card2 : c.tintHeart,
      onPrimaryContainer: c.ink,
      secondary: c.lavender,
      onSecondary: clear ? c.card : c.inkFixed,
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

  static TextTheme _text(AppColors c, {required bool clear}) {
    // Hand-lettered: the big numbers, the headline and the page and note titles.
    TextStyle hand(double size, Color color, {double? height}) => TextStyle(
      fontFamily: clear ? AppFonts.body : AppFonts.hand,
      fontSize: size,
      fontWeight: clear ? AppFontWeights.title : AppFontWeights.hand,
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
      titleMedium: nunito(AppTextSizes.bodyLarge, AppFontWeights.title, c.ink),
      bodyLarge: nunito(AppTextSizes.bodyLarge, AppFontWeights.body, c.ink),
      bodyMedium: nunito(AppTextSizes.body, AppFontWeights.body, c.ink),
      bodySmall: nunito(AppTextSizes.bodySmall, AppFontWeights.body, c.inkSoft),
      labelLarge: nunito(AppTextSizes.body, AppFontWeights.label, c.ink),
      labelSmall: nunito(AppTextSizes.caption, AppFontWeights.label, c.ink),
    );
  }

  static ThemeData _build(PencilStyle pencil) {
    final isDark = pencil.isDark;
    final brightness = isDark ? Brightness.dark : Brightness.light;
    final c = pencil.colors;
    final sticker = isDark ? AppSticker.dark : AppSticker.light;
    final text = _text(c, clear: pencil.clear);

    const padding = WidgetStatePropertyAll<EdgeInsetsGeometry>(
      EdgeInsets.symmetric(horizontal: AppSpacing.m),
    );
    const minSize = WidgetStatePropertyAll<Size>(Size(0, AppSizes.tap));
    // Only the pages of Flutter itself (the calendar, the licences) use these.
    // They follow the paper tags of the kit: red for the main action, white for
    // another, both straight with a pencil line.
    final tag = WidgetStatePropertyAll<OutlinedBorder>(
      RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppRadii.s)),
        side: BorderSide(color: c.ink, width: PencilTokens.lineWidth),
      ),
    );
    final filled = ButtonStyle(
      elevation: _flatButton,
      backgroundColor: WidgetStatePropertyAll<Color>(
        Color.alphaBlend(
          c.primary.withValues(alpha: pencil.primaryWash),
          c.card,
        ),
      ),
      foregroundColor: WidgetStatePropertyAll<Color>(pencil.onPrimaryWash),
      shape: tag,
      padding: padding,
      minimumSize: minSize,
      textStyle: WidgetStatePropertyAll<TextStyle?>(
        text.labelLarge?.copyWith(fontWeight: AppFontWeights.title),
      ),
    );
    final outlined = ButtonStyle(
      elevation: _flatButton,
      foregroundColor: WidgetStatePropertyAll<Color>(c.ink),
      backgroundColor: WidgetStatePropertyAll<Color>(c.card),
      shape: tag,
      padding: padding,
      minimumSize: minSize,
    );
    final plain = ButtonStyle(
      elevation: _flatButton,
      // Cottage red on night paper is under 4.5:1, so text buttons use ink.
      foregroundColor: WidgetStatePropertyAll<Color>(c.ink),
      padding: padding,
      minimumSize: minSize,
    );
    final popupShape = RoundedRectangleBorder(
      borderRadius: const BorderRadius.all(Radius.circular(AppRadii.s)),
      side: BorderSide(color: c.line),
    );

    return ThemeData(
      brightness: brightness,
      colorScheme: _scheme(c, brightness, clear: pencil.clear),
      // Slots the text theme leaves out (titleSmall, labelMedium) get Nunito.
      fontFamily: AppFonts.body,
      textTheme: text,
      // Icons are large by default; `UiScale` grows them with the size
      // setting.
      iconTheme: IconThemeData(color: c.ink, size: AppIconSizes.medium),
      scaffoldBackgroundColor: c.paper,
      canvasColor: c.paper,
      shadowColor: AppColors.transparent,
      extensions: <ThemeExtension<dynamic>>[
        c,
        sticker,
        AppMotion.standard,
        pencil,
      ],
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
      datePickerTheme: DatePickerThemeData(
        cancelButtonStyle: outlined,
        confirmButtonStyle: filled,
        // The red that marks today is dark on black paper: ink in Clear.
        todayForegroundColor: pencil.clear
            ? WidgetStateColor.resolveWith(
                (states) =>
                    states.contains(WidgetState.selected) ? c.onPrimary : c.ink,
              )
            : null,
      ),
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
        // Selected: lavender with fixed dark ink, in both themes (4.63:1 in
        // light, 5.1:1 in dark). Lavender with cream text was 2.3:1 in the
        // dark theme.
        selectedColor: pencil.clear ? c.ink : c.lavender,
        labelStyle: text.labelLarge?.copyWith(
          color: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? (pencil.clear ? c.card : c.inkFixed)
                : c.ink,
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

/// The fixed numbers of the hybrid pencil kit (style guide, "Hybrid pencil
/// kit"). All lengths are logical pixels (dp), angles degrees, alphas 0 to 1.
/// The same in light and dark; what differs per theme is in [PencilStyle].
abstract final class PencilTokens {
  /// Under a paper tag in the Clear look.
  static const Color clearTagEdge = Color(0xFF7A7A7A);

  // The pencil line (from experiment 01, calm variant A).

  /// Width of the main line on pieces and icons.
  static const double lineWidth = 1.4;

  /// Width of the line around cards (a touch firmer than small pieces).
  static const double frameLineWidth = 1.5;

  /// Width of the plank outline.
  static const double plankLineWidth = 1.7;

  /// Width of small rings (punched holes, nails, the mug mouth).
  static const double smallLineWidth = 1.1;

  /// Width of a string from a tag to the page top.
  static const double stringWidth = 1.0;

  /// A point of the line every this many dp.
  static const double resample = 2.4;

  /// The line tapers to [taperMin] of its width over the first [taperStart]
  /// and the last [taperEnd] dp.
  static const double taperStart = 6;
  static const double taperEnd = 10;
  static const double taperMin = 0.25;

  /// Pressure noise along the line, plus or minus.
  static const double pressure = 0.12;

  /// Wobble: two octaves, the main one with a wavelength between these.
  static const double wobbleWaveMin = 60;
  static const double wobbleWaveMax = 95;

  /// Weight of the second wobble octave (three times the frequency).
  static const double wobbleOctave2 = 0.45;

  /// Wobble amplitude on frames (cards, planks, fields).
  static const double wobbleFrameMin = 0.6;
  static const double wobbleFrameMax = 1.0;

  /// Wobble amplitude on small pieces (icons, tags, buttons, chips).
  static const double wobbleSmallMin = 0.4;
  static const double wobbleSmallMax = 0.6;

  /// Pieces at least this big (shorter side) get a second, light pass.
  static const double twoPassMin = 24;

  /// The second pass sits up to this far off the first, at this width factor.
  static const double secondPassOffset = 0.5;
  static const double secondPassWidth = 0.75;

  /// A closed outline overshoots its start corner by this much.
  static const double overshootMin = 1;
  static const double overshootMax = 2.5;

  /// At most one pencil lift (a gap of [gapMin] to [gapMax]) per piece, and
  /// only on a line of [gapEvery] or longer. Never on the bottom
  /// [gapBottomShare] of the piece, where the sliver shows through (art
  /// pass, finding 6: several lifts on a wide card read as a dashed line).
  static const double gapEvery = 120;
  static const double gapBottomShare = 0.3;
  static const double gapMin = 1;
  static const double gapMax = 2;
  static const double gapChance = 0.7;

  // The scissor cut (from experiment 03).

  /// A vertex every this many dp on straight runs, and on curved runs.
  static const double cutStraightMin = 10;
  static const double cutStraightMax = 26;
  static const double cutCurveMin = 6;
  static const double cutCurveMax = 10;

  /// Vertices are pushed sideways by up to this much.
  static const double cutJitter = 0.9;

  /// A softer push for small pieces and plates.
  static const double cutJitterSmall = 0.6;

  /// Turn (radians over 10 dp) above which a run counts as curved.
  static const double cutCurveTurn = 0.09;

  // Corner radii of the cut-outs.
  static const double cardRadius = 16;
  static const double fieldRadius = 10;
  static const double tagRadius = 6;
  static const double signRadius = 9;
  static const double plankRadius = 3;

  // The flat paper-edge sliver.

  /// Under cards, planks and mugs: 1 right, 2 down.
  static const Offset sliver = Offset(1, 2);

  /// A coloured piece's sliver is its colour times this.
  static const double underFactor = 0.74;

  /// Big paper pieces (cards, fields, the nav strip) are this opaque, around
  /// a solid core that keeps text on full paper.
  static const double rim = 0.88;

  /// The solid core of a big piece starts this far inside its edge.
  static const double rimCore = 9;

  // Hatching (from experiment 01).
  static const double hatchAngle = -20;
  static const double hatchSpacing = 3.1;
  static const double hatchWidth = 1.35;
  static const double hatchAlpha = 0.62;

  /// Share of stroke ends that stop 1 to 3 dp short of the outline.
  static const double hatchEndShort = 0.12;

  /// The shade cross: this angle, half alpha, only on the far part of the
  /// shape from the light (top left). The main hatch on a mug starts at
  /// [hatchShadeFrom] of the diagonal, the cross at [crossShadeFrom].
  static const double crossAngle = 40;
  static const double hatchShadeFrom = 0.42;
  static const double crossShadeFrom = 0.62;

  /// Width of the hatch band at the edge of a button and a tag.
  static const double buttonBand = 7;
  static const double tagBand = 4.5;

  // Plank grain.
  static const double plankGrainAngle = -1;
  static const double plankGrainWave = 130;
  static const double plankGrainAmp = 0.3;
  static const double plankGrainSpacing = 4.6;

  /// Height of the darker front band of a plank.
  static const double plankFront = 10;

  // The tooth tile (from experiment 02).

  /// The grain tile is this many pixels square, made in code at start-up.
  static const int grainTileSize = 256;
  static const int grainSeed = 11;

  /// One tile pixel covers this many dp, whatever the screen density.
  static const double grainDpPerPixel = 0.6;

  // Off-register colour plate (from experiment 05).
  static const Offset plateOffset = Offset(1.2, 0.9);
  static const double plateJitter = 0.3;
  static const double plateMax = 1.6;

  // Rotation, degrees, sign and size from the list-index hash.
  static const double cardTiltMin = 0.6;
  static const double cardTiltMax = 1.2;

  /// A card that carries text tilts at most this much.
  static const double textCardTiltMin = 0.3;
  static const double textCardTiltMax = 0.6;
  static const double tagTiltMin = 2;
  static const double tagTiltMax = 4;
  static const double badgeTiltMin = 2.5;
  static const double badgeTiltMax = 3;

  // Mug highlight: one unfilled stroke on the lit side.
  static const double highlightWidth = 3.6;
  static const double highlightHeight = 0.46;

  /// At night the highlight is the mug colour this much towards white.
  static const double highlightNightLift = 0.25;

  // The calm area under text: solid paper this far beyond the text box.
  static const double calmSide = 8;

  /// Pictures of pieces whose size changes with content (cards, mugs, tags)
  /// are recorded at sizes rounded to this, so near sizes share one.
  static const double sizeBucket = 4;

  /// Name tags are as wide as their text rounded up to this.
  static const double tagWidthBucket = 16;

  /// The most pictures the kit keeps (least recently used go first).
  static const int cacheSize = 192;

  // Sizes of the kit pieces.
  static const double buttonHeight = 56;
  static const double chipHeight = 48;
  static const double fieldHeight = 56;
  static const double badgeSize = 44;
  static const double tagString = 5;
  static const double signString = 30;
  static const double plankHeight = 54;

  /// The check mark on a chosen chip.
  static const double chipMark = AppIconSizes.small;

  /// A leading glyph on a button, and on a chip that is not chosen.
  static const double buttonGlyph = AppIconSizes.small;
  static const double chipGlyph = AppIconSizes.small;

  /// A tag that hangs from nothing (`PencilTag(hanging: false)`): padding
  /// above and below its text, and its tilt, degrees.
  static const double labelTagPadTop = 7;

  /// A section title on a tag (`PencilSectionTitle(onScene: true)`): side
  /// padding, the paper above and below the hand lettering, and the most
  /// lines a long title takes.
  static const double sectionTagPadSide = 16;
  static const double sectionTagPadTop = 9;
  static const double sectionTagPadBottom = 9;
  static const int sectionTagMaxLines = 3;
  static const double labelTagPadBottom = 8;
  static const double labelTagBodyHeight = 26;
  static const double labelTagTiltMin = 0.8;
  static const double labelTagTiltMax = 1.6;

  // The kit note (`PencilNote`, the confirm dialog and the toast).

  /// Corner radius of a note: near-square.
  static const double noteRadius = 5;

  /// The strip of tape: its size, how far it stands above the paper, and its
  /// alpha (tape is see-through, drawn as one flat colour).
  static const double tapeWidth = 56;
  static const double tapeHeight = 18;
  static const double tapeAbove = 9;
  static const double tapeAlpha = 0.85;

  /// A note's resting tilt, degrees: the "with text" card range. Only the
  /// paper tilts; its text and buttons stand straight.
  static const double noteTiltMin = 0.3;
  static const double noteTiltMax = 0.6;

  /// The confirm dialog: widest note and the room it keeps from the screen
  /// edge.
  static const double dialogMaxWidth = 340;
  static const double dialogMargin = 24;

  /// The flat scrim behind a note dialog: the dark ink at this alpha by day
  /// and at night.
  static const double dialogScrim = 0.32;
  static const double dialogScrimNight = 0.55;

  // The photo plate (`PencilPhotoPlate`, from experiment 06).

  /// Corner radius of the scissor cut round a photo.
  static const double photoRadius = 10;

  // The radio mark (`PencilRadioMark`).
  static const double radioSize = 28;

  // Doodles (style guide section 8). At most [doodlesPerScreen] steam, stars
  // or sleepy mugs per screen; the note doodles (labels, one per settings
  // note) do not count.
  static const int doodlesPerScreen = 3;
  static const Size steamSize = Size(26, 34);
  static const Size starsSize = Size(52, 34);
  static const Size sleepyMugSize = Size(96, 84);

  /// The tiny doodle by a settings note's title (`PencilDoodle.note`).
  static const Size noteDoodleSize = Size(30, 30);

  /// The one-shot star burst when a heart fills (`PencilStarBurst`, owner
  /// decision N): under 300 ms, and how far the stars grow from and to.
  static const Duration starBurst = Duration(milliseconds: 260);
  static const double starBurstFrom = 0.4;
  static const double starBurstTo = 1.15;

  /// How long after a tap on the heart its fill still counts as from the tap.
  static const Duration starBurstTapWindow = Duration(seconds: 1);

  /// Text field: side padding, the gap after the icon, the room under the
  /// text for the underline, and the padding above and below the text
  /// (15 + 18 + 15 makes a 48 dp tap target).
  static const double fieldPadSide = 14;
  static const double fieldIconGap = 10;
  static const double fieldUnderline = 5;
  static const double fieldTextPad = 15;

  /// Tag body: the least height and the padding beside the name.
  static const double tagBodyHeight = 36;
  static const double tagSidePad = 13;

  /// Labels sit this much above centre on a pill, disc or badge (the
  /// sliver below makes the optical centre lower).
  static const double labelLift = 2;

  /// Sign board padding around the lettering.
  static const double signPadSide = 14;
  static const double signPadTop = 5;
  static const double signPadBottom = 8;
  static const double signMinText = 24;

  /// The sign's hand lettering follows the system text size up to this
  /// factor (it starts large; at 2.0 a long title outgrew the screen).
  static const double signMaxTextScale = 1.3;

  /// A long sign title is set smaller (down to 20 dp) to keep to this many
  /// lines.
  static const int signMaxLines = 2;

  /// Hand lettering tilts each word up to [glyphTilt] degrees and lifts it
  /// up to [glyphRise] dp, from [handJitterFrom] dp text size up.
  static const double handJitterFrom = 28;
  static const double glyphTilt = 2;
  static const double glyphRise = 0.8;
}

/// The pool of lamplight on the evening paper (dark mode only): flat steps
/// from the paper up, each inside the one before. The last one is the
/// lightest paper any text stands on, so contrast is measured against all of
/// them (`app_theme_test.dart`).
abstract final class LampTokens {
  /// The widest step first.
  static const List<Color> steps = [
    Color(0xFF302B33),
    Color(0xFF383037),
    Color(0xFF41373A),
  ];

  /// The size of each step, as a share of the widest.
  static const List<double> scales = [1, 0.74, 0.47];

  /// The centre's height, and the widest step's radii, as shares of the
  /// page. It ends above the low front lip of a page, which is plain paper.
  static const double centreY = 0.62;
  static const double radiusX = 0.76;
  static const double radiusY = 0.32;

  /// How far an edge strays from the ellipse: cut by hand.
  static const double wobble = 0.018;
}

/// The status and navigation bar in the evening, and what a window has
/// before any evening: Android's own defaults for the light theme, set again
/// only after an evening so the day looks as it did.
abstract final class AppBars {
  static const SystemUiOverlayStyle evening = SystemUiOverlayStyle(
    statusBarColor: AppColors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Color(0xFF2A2732),
    systemNavigationBarDividerColor: Color(0xFF2A2732),
    systemNavigationBarIconBrightness: Brightness.light,
  );

  /// Over a camera page, which is dark: light status bar icons.
  static const SystemUiOverlayStyle camera = SystemUiOverlayStyle(
    statusBarColor: AppColors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
  );

  /// Back on the light paper after a camera page: dark status bar icons.
  static const SystemUiOverlayStyle afterCamera = SystemUiOverlayStyle(
    statusBarColor: AppColors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
  );

  static const SystemUiOverlayStyle day = SystemUiOverlayStyle(
    // Dark icons: the pages keep light paper behind the status bar.
    statusBarColor: AppColors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
    systemNavigationBarColor: Color(0xFF000000),
    systemNavigationBarDividerColor: Color(0xFF000000),
    systemNavigationBarIconBrightness: Brightness.light,
  );
}

/// The pop-up book (style guide sections 1, 2 and 10; plan of 2026-12-09):
/// page geometry, depth, flat shadows and the die-cut edge. Times of a page
/// change are in `BookMotion` (`app_motion.dart`).
abstract final class BookTokens {
  /// Where the crease (the back wall's hinge) sits at rest, as a share of
  /// the page height: Home Shelf, the short pages (Not yet owned,
  /// Overview), the Mug detail spread and Settings with its sub-pages.
  static const double creaseTall = 0.36;
  static const double creaseShort = 0.26;
  static const double creaseSpread = 0.51;
  static const double creaseLow = 0.21;

  /// From this text scale on, every crease is the header band only: the
  /// wall gives its room to the text.
  static const double largeTextScale = 1.6;

  /// Above this text growth (the size step times the phone's font size) a row
  /// of two buttons, or a label beside a field, stacks.
  static const double stackTextScale = 1.25;

  /// The header band is the header's height plus this much air; the floor
  /// sheet stops at the band when it scrolls up.
  static const double headerBandGap = 8;

  /// First guess of the header height (the title sign), used until the
  /// header is measured after the first frame.
  static const double headerGuess = 64;

  /// A window on its side with less than this over the keyboard has no room
  /// for the header ([BookPage]).
  static const double lowWindow = 320;

  /// A screen on its side under this height (a phone) is low: the tabbed
  /// pages show the scene in the header band only, and the ribbon is short.
  static const double lowScreen = 500;

  /// Whether a window of [size] is a low screen ([lowScreen]).
  static bool isLow(Size size) =>
      size.width > size.height && size.height < lowScreen;

  /// From this page width on (an unfolded phone, a tablet) the scene stands
  /// without its front strip, which would hide the rest of it.
  static const double wideFrom = 600;

  /// The widest printed column: on a wider page it stands in the middle, so
  /// lines stay readable and buttons stay buttons.
  static const double floorColumn = 640;

  /// The back wall stands this far in from both sides of the page, and
  /// starts this far below the top safe area.
  static const double wallInset = 16;
  static const double wallTop = 8;

  /// The gutter at the spine (left edge): flat ink bands, widths from the
  /// edge inwards, each at its own ink alpha. No gradient.
  static const List<double> gutterBands = [4, 4, 6];
  static const List<double> gutterAlphas = [0.16, 0.09, 0.04];

  /// The page stack at the right and bottom edges: this many pencil lines,
  /// this far apart, at this ink alpha.
  static const int stackLines = 3;
  static const double stackLineGap = 2;
  static const double stackLineAlpha = 0.28;

  /// The room the page stack takes at an edge.
  static const double stackEdge = stackLines * stackLineGap + 1;

  /// Eye distance of a standing piece's perspective, in dp.
  static const double perspective = 900;

  /// A piece that lies flat is tipped back this many degrees, not 90, so it
  /// never turns edge-on (an edge-on piece would vanish and pop back).
  static const double foldDegrees = 84;

  /// The flat cast shadow: this offset per depth step, scaled by how far the
  /// piece stands, filled in ink at one fixed alpha (day, night). Never
  /// blurred (owner decision D4).
  static const Offset shadowOffset = Offset(5, 6);
  static const double shadowAlphaDay = 0.18;
  static const double shadowAlphaNight = 0.26;

  /// The shadow alpha for a page in [dark].
  static double shadowAlpha({required bool dark}) =>
      dark ? shadowAlphaNight : shadowAlphaDay;

  /// The white paper margin of a die-cut piece, in dp.
  static const double dieCutMargin = 3;

  /// Multiplied over a baked photo cut-out at night, so its pale paper margin
  /// does not glow on the night page. Part of the one colour filter on the
  /// image paint (`cutoutFilter`).
  static const Color cutoutNightTint = Color(0xFFD6C9B8);

  /// The same for a mug cut close to the china (no paper round it): lamplight,
  /// a little dimmer and warmer than by day.
  static const Color chinaNightTint = Color(0xFFEBE0CF);

  /// A cut-out of a mug the user does not own: this share of its colour is
  /// taken out (0 = untouched, 1 = grey) and this share is faded toward the
  /// paper tone [cutoutFadeTone] (`cutoutFilter`).
  static const double cutoutGrey = 0.88, cutoutFade = 0.18;
  static const Color cutoutFadeTone = Color(0xFFE9E1CF);

  /// Byte cap of the image tier of the picture cache (moving pieces).
  static const int imageCacheBytes = 24 << 20;

  /// Scroll parallax: how far each depth moves per scrolled dp. The floor
  /// moves with the list; the stage stops when the floor reaches the header.
  static const double parallaxWall = 0.25;
  static const double parallaxFar = 0.45;
  static const double parallaxMid = 0.65;

  /// The big mug of the Mug page: a gentle rise, slower than the stage it
  /// stands on (owner, 2026-12-25).
  static const double parallaxMug = 0.3;
  static const double parallaxFloor = 1;

  /// Strips lean back up to this many degrees as the floor covers them.
  /// Reduced motion never leans.
  static const double leanDegrees = 25;

  /// The valley fold under the crease, flat bands on the floor sheet at the
  /// shadow alpha: [creaseBand] dp, then a stepped second band of
  /// [creaseBandStep] dp at [creaseBandStepAlpha] of that alpha. It turns
  /// into the sheet edge ([sheetEdgeShadow], [sheetEdgeLine]) as the floor
  /// slides up over the stage, over the first [sheetEdgeRamp] dp of scroll.
  static const double creaseBand = 8;
  static const double creaseBandStep = 4;
  static const double creaseBandStepAlpha = 0.5;
  static const double sheetEdgeShadow = 4;
  static const double sheetEdgeLine = 1.5;
  static const double sheetEdgeRamp = 48;

  /// The flat ink of the crease bands and the sheet edge at night: darker
  /// than the night paper, since the shared shadow ink (a mid dark) cannot be
  /// seen on it.
  static const Color creaseBandNight = Color(0xBF17121A);

  /// On a page without index tabs the scene's front strip is a low lip of
  /// this height: no prop taller than it, so it never covers printed text.
  static const double frontLip = 28;

  /// The paper lift at the end of a scroll (`PaperLift`, timing in
  /// `AppMotion.liftSettle`): the floor sheet, hinged at the spine, lifts its
  /// free edge up to [liftRise] dp, and the flat shadow of the lifted edge
  /// grows by up to [liftShadow] dp. The finger drags [liftDrag] dp past the
  /// end for the full lift; a fling that hits the end lifts by its speed over
  /// [liftFlingVelocity] dp/s, at most [liftFlingMax] of the full lift.
  static const double liftRise = 8;
  static const double liftShadow = 4;
  static const double liftDrag = 96;
  static const double liftFlingVelocity = 3000;
  static const double liftFlingMax = 0.6;

  /// The bottom bar, a torn paper strip (owner pick B, 2026-12-19). It is at
  /// most [stripWidth] wide and floats [stripFloat] above the bottom edge.
  /// Its body is at least [stripBody] tall (one-line labels; it grows for
  /// two). The chosen item is a sticker disc that pops [stripPop] above the
  /// strip.
  static const double stripWidth = 480;
  static const double stripFloat = 10;

  /// The drawn lower edge runs up to this far above the strip's own foot.
  static const double stripEdge = 6;
  static const double stripBody = 74;
  static const double stripPop = 18;

  /// A newly chosen item rises this far into its disc, with one overshoot.
  static const double tabRise = 17;

  /// Smallest hit height of a tab (the slot is the strip's full height).
  static const double tabMinHeight = 56;

  /// Hit box of the ribbon bookmark and the dog-ear corner.
  static const double ribbonWidth = 60;
  static const Size ribbonHit = Size(ribbonWidth, 96);
  static const double dogEarWidth = 80, dogEarHeight = 64;

  /// One critter in about this many page changes (owner decision D8).
  static const int gagRatio = 3;

  /// The most pieces that move in one page change; the rest stand at once.
  static const int maxMovingPieces = 16;
}

/// Tokens of the Settings and sub-pages, dialogs and toasts: package E
/// edits only this class.
abstract final class PagesBookTokens {
  /// A dialog flap lies folded back this many degrees on its top crease and
  /// unfolds to flat (X axis, from a snapshot).
  static const double flapDegrees = 90;

  /// A toast slip starts this far below its resting place, as a share of
  /// its own height: it rises out of the page stack.
  static const double slipRise = 1.2;

  /// Eye distance of the flap's perspective, in dp.
  static const double flapPerspective = 500;
}

/// What the pencil kit draws differently in light and dark: the line and
/// hatch strengths, the tooth, the washes and the night colours. The palette
/// itself is [colors]; read the style with `context.pencil`.
///
/// Two instances exist ([light] and [dark]); [lerp] snaps between them, so the
/// picture cache never sees a blend. The cache keys on the style by identity
/// (no value equality): never call [copyWith] in a build method, or every
/// build records new pictures. Make a variant once, as a constant or a
/// field.
@immutable
class PencilStyle extends ThemeExtension<PencilStyle> {
  const PencilStyle({
    required this.isDark,
    required this.colors,
    required this.lineAlpha,
    required this.secondPassAlpha,
    required this.hatchBoost,
    required this.knockCoverage,
    required this.plateToothCoverage,
    required this.plateToothMix,
    required this.grainAlpha,
    required this.smallSliver,
    required this.primaryWash,
    required this.chipWash,
    required this.tagWash,
    required this.badgeWash,
    this.clear = false,
    this.lineScale = 1,
  });

  /// True for the Clear look: high contrast and plain letters (style guide,
  /// "Clear").
  final bool clear;

  /// Every pencil outline is this much wider.
  final double lineScale;

  /// True for the night set.
  final bool isDark;

  /// The Cottage palette of the same theme.
  final AppColors colors;

  /// The ink line: 85 percent by day, cream at 72 percent at night.
  final double lineAlpha;

  /// The second pass: 35 percent by day, 22 at night.
  final double secondPassAlpha;

  /// Hatching gets this much more alpha at night.
  final double hatchBoost;

  /// Paper-coloured knock-out specks over hatch bands (share of the area).
  final double knockCoverage;

  /// Specks on a mug's colour plate. Fewer than [knockCoverage], and tinted
  /// (see [plateToothMix]) so they read as pencil tooth, not chipped enamel.
  final double plateToothCoverage;

  /// A plate speck is the plate colour this far towards the paper.
  final double plateToothMix;

  /// Ink grain over paper and cards, at its peak (half on average).
  final double grainAlpha;

  /// The sliver of a small piece (button, chip, tag, badge, sticker). Null
  /// at night: small pieces have none.
  final Offset? smallSliver;

  /// Cottage wash of the primary button: 45 percent, 50 deeper at night.
  final double primaryWash;

  /// Wash of a selected chip.
  final double chipWash;

  /// Wash of a coloured tag, of the "x2" badge and of an on switch.
  final double tagWash;
  final double badgeWash;

  /// The flat paper-edge colour (style guide: `#E2D8C3`, `#1B1F2B` at night).
  Color get edge => colors.paperEdge;

  /// The rough paper fibre under a torn edge (the bottom bar): white by day,
  /// the paper-edge colour at night.
  Color get tearFibre => clear
      ? colors.card
      : isDark
      ? edge
      : const Color(0xFFFFFFFF);

  /// The hatch alpha [a] for this theme.
  double hatch(double a) => (a + hatchBoost).clamp(0.0, 1.0);

  /// What the scene pictures are washed with in the Clear look, on the image
  /// paint itself: a calmer scene. Null for none.
  Color? get sceneWash => clear ? colors.paper.withValues(alpha: .35) : null;

  /// A darker tone of [c] for hatching and the sliver under colour.
  static Color under(Color c) => Color.from(
    alpha: c.a,
    red: c.r * PencilTokens.underFactor,
    green: c.g * PencilTokens.underFactor,
    blue: c.b * PencilTokens.underFactor,
  );

  /// The colour of the tooth specks on a colour [plate].
  Color toothOn(Color plate) => Color.lerp(plate, colors.card, plateToothMix)!;

  /// The mug highlight: bare paper by day, the plate lifted at night (never
  /// bare paper at night: it reads as a hole).
  Color highlightOn(Color plate) => isDark
      ? Color.lerp(
          plate,
          const Color(0xFFFFFFFF),
          PencilTokens.highlightNightLift,
        )!
      : colors.card;

  /// A kit label: [base] (the theme's Nunito) at [size] and [weight] in
  /// [color], or transparent while [debugPencilHideText] is on.
  static TextStyle label(
    TextStyle base,
    double size,
    Color color, {
    FontWeight weight = AppFontWeights.label,
  }) => base.copyWith(
    fontSize: size,
    fontWeight: weight,
    color: kDebugMode && debugPencilHideText ? AppColors.transparent : color,
    height: 1.1,
  );

  /// Hand lettering: [base] (the theme's Patrick Hand) at [size] in [color].
  static TextStyle hand(TextStyle base, double size, Color color) =>
      base.copyWith(
        fontSize: size,
        color: kDebugMode && debugPencilHideText
            ? AppColors.transparent
            : color,
        height: 1.1,
      );

  /// Text colour on a [wash] of [accent] over card paper: the theme ink or
  /// the fixed dark ink, whichever stands out more (a light wash at night
  /// needs the dark ink).
  Color inkOnWash(Color accent, double wash) {
    final bg = Color.alphaBlend(
      accent.withValues(alpha: wash),
      colors.card,
    ).computeLuminance();
    double ratio(Color c) {
      final l = c.computeLuminance();
      return (math.max(l, bg) + 0.05) / (math.min(l, bg) + 0.05);
    }

    return ratio(colors.ink) >= ratio(colors.inkFixed)
        ? colors.ink
        : colors.inkFixed;
  }

  /// Label colour on the primary wash: ink by day, cream at night.
  Color get onPrimaryWash => isDark || clear ? colors.onPrimary : colors.ink;

  /// A section title (art pass, finding 5): Patrick Hand 22 in ink. Put it
  /// [AppSpacing.sectionAbove] below what comes before and
  /// [AppSpacing.sectionBelow] above what follows, or use
  /// `PencilSectionTitle`, which does both.
  TextStyle get sectionTitle => TextStyle(
    fontFamily: clear ? AppFonts.body : AppFonts.hand,
    // The plain letters are wider than the hand: smaller, for as few lines.
    fontSize: clear ? AppTextSizes.handMin : AppTextSizes.section,
    fontWeight: clear ? AppFontWeights.title : AppFontWeights.hand,
    height: 1.1,
    color: kDebugMode && debugPencilHideText
        ? AppColors.transparent
        : colors.ink,
  );

  static const PencilStyle light = PencilStyle(
    isDark: false,
    colors: AppColors.light,
    lineAlpha: 0.85,
    secondPassAlpha: 0.35,
    hatchBoost: 0,
    knockCoverage: 0.08,
    plateToothCoverage: 0.05,
    plateToothMix: 0.35,
    grainAlpha: 0.06,
    smallSliver: Offset(0.5, 1),
    primaryWash: 0.45,
    chipWash: 0.40,
    tagWash: 0.60,
    badgeWash: 0.75,
  );

  static const PencilStyle dark = PencilStyle(
    isDark: true,
    colors: AppColors.dark,
    lineAlpha: 0.72,
    secondPassAlpha: 0.22,
    hatchBoost: 0.10,
    knockCoverage: 0.12,
    plateToothCoverage: 0.06,
    // Night specks barely off the plate: at 35 percent toward the night
    // card they read as pitting on yellow mugs (art pass 2, rank 10).
    plateToothMix: 0.06,
    grainAlpha: 0.08,
    smallSliver: null,
    primaryWash: 0.90,
    chipWash: 0.45,
    tagWash: 0.92,
    badgeWash: 0.92,
  );

  static final PencilStyle clearLight = _clear(ClearColors.light, dark: false);
  static final PencilStyle clearDark = _clear(ClearColors.dark, dark: true);

  static PencilStyle _clear(AppColors colors, {required bool dark}) =>
      PencilStyle(
        isDark: dark,
        colors: colors,
        clear: true,
        lineScale: 1.8,
        lineAlpha: 1,
        // One firm line, no grain, no specks.
        secondPassAlpha: 0,
        hatchBoost: 0,
        knockCoverage: 0,
        plateToothCoverage: 0,
        plateToothMix: 0,
        grainAlpha: 0,
        smallSliver: null,
        primaryWash: 1,
        chipWash: 1,
        tagWash: .3,
        badgeWash: 1,
      );

  @override
  PencilStyle copyWith({AppColors? colors}) => PencilStyle(
    isDark: isDark,
    colors: colors ?? this.colors,
    lineAlpha: lineAlpha,
    secondPassAlpha: secondPassAlpha,
    hatchBoost: hatchBoost,
    knockCoverage: knockCoverage,
    plateToothCoverage: plateToothCoverage,
    plateToothMix: plateToothMix,
    grainAlpha: grainAlpha,
    smallSliver: smallSliver,
    primaryWash: primaryWash,
    chipWash: chipWash,
    tagWash: tagWash,
    badgeWash: badgeWash,
    clear: clear,
    lineScale: lineScale,
  );

  /// Pencil drawings do not blend: the nearer set wins.
  @override
  PencilStyle lerp(PencilStyle? other, double t) {
    if (other == null) return this;
    return t < 0.5 ? this : other;
  }
}

/// Reads the pencil kit style: `context.pencil.lineAlpha`.
extension PencilThemeContext on BuildContext {
  PencilStyle get pencil =>
      Theme.of(this).extension<PencilStyle>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? PencilStyle.dark
          : PencilStyle.light);
}

/// Test switch: when true, every kit text is drawn transparent, so a test
/// can measure the pixels behind it. Honoured in debug builds only.
bool debugPencilHideText = false;

/// The palettes of the Clear look: black on white, and white on black. Words
/// reach 7:1, edges and signs 4.5:1 (`test/theme/clear_look_test.dart`).
abstract final class ClearColors {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _black = Color(0xFF000000);

  static final AppColors light = AppColors.light.copyWith(
    paper: _white,
    card: _white,
    card2: const Color(0xFFE4E4E4),
    cover: _white,
    sceneFallback: const Color(0xFFE8E8E8),
    ink: _black,
    inkSoft: const Color(0xFF2E2E2E),
    inkDisabled: const Color(0xFF6B6B6B),
    line: _black,
    pencil: _black,
    inkFixed: _black,
    inkFixedSoft: const Color(0xFF2E2E2E),
    pencilFixed: _black,
    cream: _white,
    cottage: const Color(0xFFA3261A),
    spruce: const Color(0xFF0B5A2C),
    lavender: const Color(0xFF4B3FA0),
    lamp: const Color(0xFFFFC83D),
    heart: const Color(0xFFC2183A),
    primary: const Color(0xFF8E1F14),
    onPrimary: _white,
    tape: const Color(0xFFFFD75E),
    outline: _black,
    danger: const Color(0xFF8E1F14),
    onDanger: _white,
    noteLamp: const Color(0xFFFFF0B8),
    noteLavender: const Color(0xFFE6E2FF),
    noteSpruce: const Color(0xFFD9F2E0),
    noteHeart: const Color(0xFFFFE0E4),
    noteInk: _black,
    noteInkSoft: const Color(0xFF2E2E2E),
    notePencil: _black,
    paperEdge: const Color(0xFF8C8C8C),
  );

  static final AppColors dark = AppColors.dark.copyWith(
    paper: _black,
    card: _black,
    card2: const Color(0xFF333333),
    cover: _black,
    sceneFallback: const Color(0xFF1C1C1C),
    ink: _white,
    inkSoft: const Color(0xFFE6E6E6),
    inkDisabled: const Color(0xFF8F8F8F),
    line: _white,
    pencil: _white,
    inkFixed: _black,
    inkFixedSoft: const Color(0xFF2E2E2E),
    cream: _white,
    cottage: const Color(0xFFFF8A7A),
    spruce: const Color(0xFF5FD38A),
    lavender: const Color(0xFFB9AEFF),
    lamp: const Color(0xFFFFC83D),
    heart: const Color(0xFFFF8FA3),
    primary: const Color(0xFF921E14),
    onPrimary: _white,
    tape: const Color(0xFFB79A3A),
    outline: _white,
    danger: const Color(0xFFFF8A7A),
    onDanger: _black,
    noteLamp: const Color(0xFF4A3500),
    noteLavender: const Color(0xFF332C66),
    noteSpruce: const Color(0xFF123D24),
    noteHeart: const Color(0xFF5A1626),
    noteInk: _white,
    noteInkSoft: const Color(0xFFE6E6E6),
    notePencil: _white,
    sceneDim: const Color(0x99000000),
    paperEdge: const Color(0xFF8C8C8C),
  );
}
