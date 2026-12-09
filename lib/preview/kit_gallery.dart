// The pencil kit gallery: a design tool of the web preview (`#/kit`), never
// part of the app. Its sample words are test text, not UI strings.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../models/app_settings.dart';
import '../strings.dart';
import '../theme/app_theme.dart';
import '../ui/icons/pencil_icons.dart';
import '../ui/pencil/pencil.dart';
import '../ui/widgets/scene_thumb.dart';

/// Every kit widget on two phone pages, in the theme of [dark]. Page 1
/// shows the pieces as Home and Settings ship them, in English (art pass 3,
/// finding 14). Shoot them with `tools/preview.sh <port> /kit /kit2` (docs/preview.md).
class KitGalleryApp extends StatelessWidget {
  const KitGalleryApp({
    super.key,
    required this.dark,
    this.reduced = true,
    this.page = 1,
  });

  final bool dark;

  /// 1: the first kit; 2: the round 2 pieces.
  final int page;

  /// Reduced motion (the preview default), so a shot never catches a lift.
  final bool reduced;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: dark ? AppTheme.dark : AppTheme.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
      child: child!,
    ),
    home: Scaffold(body: page == 2 ? const KitGallery2() : const KitGallery()),
  );
}

/// The gallery page itself (also used by the kit tests).
class KitGallery extends StatefulWidget {
  const KitGallery({super.key});

  @override
  State<KitGallery> createState() => _KitGalleryState();
}

/// Sample text of the gallery (a design tool, not a UI string).
const String _sound = 'Sound', _music = 'Music';
const String _cardText = 'A card with text keeps a calm core of solid paper.';

/// The room Home's Settings sticker takes, and the same on the left.
const double _side = AppSizes.tap + AppSpacing.m;

class _KitGalleryState extends State<KitGallery> {
  bool _chip = true;
  bool _switch = true;
  int _nav = 0;

  @override
  Widget build(BuildContext context) {
    // The snapped palette: appColors blends through the theme fade, and a
    // blended mug colour would record a new picture every frame.
    final c = context.pencil.colors;
    final mugs = [
      (c.cottage, PencilMugShape.straight, PencilMugPattern.band),
      (c.spruce, PencilMugShape.belly, PencilMugPattern.dots),
      (c.lavender, PencilMugShape.taper, PencilMugPattern.plain),
      (c.lamp, PencilMugShape.belly, PencilMugPattern.band),
      (c.heart, PencilMugShape.straight, PencilMugPattern.stripe),
      (c.pencil, PencilMugShape.taper, PencilMugPattern.dots),
    ];
    return PaperPage(
      child: SafeArea(
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Home's header as it ships: the app name on the sign, the
                // Settings sticker at the right edge, the same room left.
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(width: _side),
                    Expanded(
                      child: Center(
                        child: PencilSignTitle(
                          Strings.appName,
                          stringLength: 6,
                          size: AppTextSizes.headline,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: _side,
                      child: Align(
                        alignment: AlignmentDirectional.topEnd,
                        child: PencilStickerButton(
                          glyph: PencilGlyph.settings,
                          label: Strings.navSettings,
                          onPressed: () {},
                        ),
                      ),
                    ),
                  ],
                ),
                // The search field of Not yet owned.
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.m,
                    vertical: AppSpacing.s,
                  ),
                  child: PencilTextField(hint: Strings.searchHint),
                ),
                const SizedBox(height: 8),
                _ShelfRow(mugs: mugs.sublist(0, 3), first: 0, badge: true),
                const SizedBox(height: 4),
                _ShelfRow(mugs: mugs.sublist(3), first: 3),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      PencilButton(label: 'Add', onPressed: () {}),
                      const SizedBox(width: 12),
                      PencilButton(
                        label: 'Cancel',
                        primary: false,
                        index: 1,
                        onPressed: () {},
                      ),
                      const Spacer(),
                      PencilSwitch(
                        value: _switch,
                        semanticLabel: _sound,
                        onChanged: (v) => setState(() => _switch = v),
                      ),
                      const SizedBox(width: 8),
                      PencilSwitch(
                        value: !_switch,
                        semanticLabel: _music,
                        onChanged: (v) => setState(() => _switch = !v),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      const PencilButton(label: 'Later', onPressed: null),
                      const SizedBox(width: 12),
                      Expanded(
                        child: PencilCard(
                          index: 4,
                          child: Text(
                            _cardText,
                            style: pencilLabelStyle(
                              context,
                              AppTextSizes.body,
                              c.ink,
                              weight: AppFontWeights.body,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // A lavender note as on Settings: its chips take a spruce wash
                // (PencilChip.selectedTint), and the note doodles.
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: PencilNote(
                    tint: PencilTint.lavender,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            PencilChip(
                              label: 'All',
                              selected: _chip,
                              selectedTint: c.spruce,
                              onSelected: (v) => setState(() => _chip = v),
                            ),
                            const SizedBox(width: 8),
                            PencilChip(
                              label: 'Wishlist',
                              index: 1,
                              selected: !_chip,
                              selectedTint: c.spruce,
                              onSelected: (v) => setState(() => _chip = !v),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            for (final kind in PencilDoodleKind.notes)
                              PencilDoodle.note(kind),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 12,
              child: Center(
                child: PencilNavStrip(
                  selected: _nav,
                  onSelected: (i) => setState(() => _nav = i),
                  // Home's three tabs.
                  items: [
                    PencilNavItem(PencilGlyph.mug, Strings.tabShelf),
                    PencilNavItem(
                      PencilGlyph.wishlistOutline,
                      Strings.tabMissing,
                    ),
                    PencilNavItem(PencilGlyph.overview, Strings.navOverview),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

typedef _Mug = (Color, PencilMugShape, PencilMugPattern);

/// One plank with three mug cards overlapping its top edge by 4 dp, a name
/// tag under each card and, on the first row, an "x2" badge.
class _ShelfRow extends StatelessWidget {
  const _ShelfRow({
    required this.mugs,
    required this.first,
    this.badge = false,
  });

  final List<_Mug> mugs;
  final int first;
  final bool badge;

  static const _names = [
    'Rowanberry',
    'Spruce wood',
    'Lavender',
    'Lantern',
    'Rosehip',
    'Grandma',
  ];

  static const double _cardW = 104, _cardH = 120;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 202,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        const Positioned(
          left: 16,
          right: 16,
          top: _cardH - 4,
          child: PencilPlank(),
        ),
        Positioned(
          left: 16,
          right: 16,
          top: 0,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (var i = 0; i < mugs.length; i++)
                Column(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        SizedBox(
                          width: _cardW,
                          height: _cardH,
                          child: PencilCard(
                            index: first + i,
                            carriesText: false,
                            padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
                            onTap: () {},
                            semanticLabel: _names[first + i],
                            child: PencilMug(
                              color: mugs[i].$1,
                              shape: mugs[i].$2,
                              pattern: mugs[i].$3,
                            ),
                          ),
                        ),
                        if (badge && i == 1)
                          const Positioned(
                            right: -12,
                            top: -10,
                            child: PencilBadge(label: 'x2'),
                          ),
                      ],
                    ),
                    PencilTag(
                      label: _names[first + i],
                      index: first + i,
                      // One tag that marks a state, for the contrast check.
                      accent: first + i == 4
                          ? context.pencil.colors.lamp
                          : null,
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Sample text of the second page (a design tool, not UI strings).
const String _longName = 'Kettle on the Stove';
const String _tooLongName = 'Little Lighthouse on the Far Northern Shore';
const String _dialogText = 'This replaces the mugs on this phone.';
const String _toastText = 'On the shelf!';
const String _softText = 'From the guide';

/// The second gallery page: the round 2 pieces (art pass, WP1). A leading
/// glyph on a button and a chip, the radio mark, the section title, tinted
/// cards, plain and two-line tags, photo plates, the three doodles, a note
/// and the confirm dialog's note.
class KitGallery2 extends StatefulWidget {
  const KitGallery2({super.key});

  @override
  State<KitGallery2> createState() => _KitGallery2State();
}

class _KitGallery2State extends State<KitGallery2> {
  bool _wish = true;
  bool _heart = false;
  int _radio = 0;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final c = style.colors;
    final body = pencilLabelStyle(
      context,
      AppTextSizes.body,
      c.ink,
      weight: AppFontWeights.body,
    );
    Widget stat(PencilTint tint, String n, String label, int i) => Expanded(
      child: PencilCard(
        tint: tint,
        index: 20 + i,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              n,
              style: PencilStyle.hand(
                Theme.of(context).textTheme.displayMedium!,
                AppTextSizes.display,
                c.ink,
              ),
            ),
            Text(label, style: body),
          ],
        ),
      ),
    );
    return PaperPage(
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              Row(
                children: [
                  PencilButton(
                    label: 'Wish',
                    primary: false,
                    glyph: PencilGlyph.wishlistOutline,
                    onPressed: () {},
                  ),
                  const SizedBox(width: 8),
                  PencilButton(
                    label: 'Wished',
                    primary: false,
                    index: 1,
                    glyph: PencilGlyph.wishlistFilled,
                    onPressed: () {},
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  PencilChip(
                    label: 'Wishlist',
                    selected: _wish,
                    glyph: _wish
                        ? PencilGlyph.wishlistFilled
                        : PencilGlyph.wishlistOutline,
                    onSelected: (v) => setState(() => _wish = v),
                  ),
                  const Spacer(),
                  for (var i = 0; i < 2; i++)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: GestureDetector(
                        onTap: () => setState(() => _radio = i),
                        child: PencilRadioMark(selected: _radio == i),
                      ),
                    ),
                  const SizedBox(width: 8),
                ],
              ),
              // Over a scene the title stands on a tag (art pass 2, N2).
              const PencilSectionTitle('By series', onScene: true),
              Row(
                children: [
                  stat(PencilTint.lamp, '12', 'Owned', 0),
                  const SizedBox(width: 6),
                  stat(PencilTint.lavender, '3', 'Wanted', 1),
                  const SizedBox(width: 6),
                  stat(PencilTint.spruce, '40', 'Shops', 2),
                  const SizedBox(width: 6),
                  stat(PencilTint.heart, '2', 'Twice', 3),
                ],
              ),
              const SizedBox(height: 12),
              const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PencilTag(label: '7 mugs', hanging: false),
                  SizedBox(width: 16),
                  SizedBox(
                    width: 104,
                    child: Center(
                      child: PencilTag(label: _longName, maxLines: 2),
                    ),
                  ),
                  SizedBox(width: 12),
                  SizedBox(
                    width: 104,
                    child: Center(
                      child: PencilTag(
                        label: _tooLongName,
                        maxLines: 2,
                        index: 1,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const SizedBox(
                    width: 96,
                    height: 96,
                    child: PencilPhotoPlate(child: _TestPhoto()),
                  ),
                  const SizedBox(width: 12),
                  const Column(
                    children: [
                      SceneThumb(
                        sceneId: 'pencil-meadow-day',
                        style: SceneStyleSet.pencil,
                      ),
                      SizedBox(height: 8),
                      SceneThumb(
                        sceneId: 'ink-spruce-wood',
                        style: SceneStyleSet.ink,
                      ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  const PencilDoodle.steam(),
                  const SizedBox(width: 8),
                  // Stars only as the one-shot burst when the heart fills
                  // from a tap (decision N): tap the heart to see it.
                  PencilStarBurst(
                    filled: _heart,
                    child: PencilStickerButton(
                      glyph: _heart
                          ? PencilGlyph.wishlistFilled
                          : PencilGlyph.wishlistOutline,
                      label: 'Wishlist',
                      onPressed: () => setState(() => _heart = !_heart),
                    ),
                  ),
                  const Spacer(),
                  const PencilDoodle.sleepyMug(),
                ],
              ),
              const SizedBox(height: 4),
              Expanded(
                child: PencilNoteDialog(
                  title: 'Replace your shelf?',
                  tint: PencilTint.lavender,
                  content: const Text(_dialogText),
                  actions: [
                    PencilButton(
                      label: 'Keep',
                      primary: false,
                      index: 1,
                      onPressed: () {},
                    ),
                    PencilButton(label: 'Replace', onPressed: () {}),
                  ],
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  const SizedBox(
                    width: 150,
                    child: PencilNote(
                      tint: PencilTint.spruce,
                      child: Text(_toastText, textAlign: TextAlign.center),
                    ),
                  ),
                  // Soft note text on the lamp note: its night tint is set
                  // by this contrast (art pass 3, finding 6).
                  SizedBox(
                    width: 150,
                    child: PencilNote(
                      tint: PencilTint.lamp,
                      child: Text(
                        _softText,
                        textAlign: TextAlign.center,
                        style: pencilLabelStyle(
                          context,
                          AppTextSizes.body,
                          c.noteInkSoft,
                          weight: AppFontWeights.body,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

/// A stand-in photo for the plate, drawn in code (no image file): a window,
/// a shelf and a mug in flat colour.
class _TestPhoto extends StatelessWidget {
  const _TestPhoto();

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _TestPhotoPainter(context.pencil.colors));
}

class _TestPhotoPainter extends CustomPainter {
  const _TestPhotoPainter(this.c);

  final AppColors c;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = c.tintLavender);
    canvas.drawRect(
      Rect.fromLTWH(0, h * 0.7, w, h * 0.3),
      Paint()..color = c.plank,
    );
    canvas.drawRect(
      Rect.fromLTWH(w * 0.3, h * 0.28, w * 0.34, h * 0.42),
      Paint()..color = c.cottage,
    );
    canvas.drawRect(
      Rect.fromLTWH(w * 0.64, h * 0.36, w * 0.1, h * 0.2),
      Paint()..color = c.cottage,
    );
  }

  @override
  bool shouldRepaint(_TestPhotoPainter old) => old.c != c;
}
