// The pencil kit gallery: a design tool of the web preview (`#/kit`), never
// part of the app. Its sample words are test text, not UI strings.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/strings_nb.dart';
import '../theme/app_theme.dart';
import '../ui/icons/pencil_icons.dart';
import '../ui/pencil/pencil.dart';

/// Every kit widget on one phone page, in the theme of [dark]. Shoot it with
/// `tools/preview.sh <port> /kit` (docs/preview.md).
class KitGalleryApp extends StatelessWidget {
  const KitGalleryApp({super.key, required this.dark, this.reduced = true});

  final bool dark;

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
    home: const Scaffold(body: KitGallery()),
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
      (c.heart, PencilMugShape.straight, PencilMugPattern.dots),
      (c.pencil, PencilMugShape.taper, PencilMugPattern.band),
    ];
    return PaperPage(
      child: SafeArea(
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const SizedBox(width: 60),
                    const Expanded(
                      child: Center(child: PencilSignTitle('Shelf')),
                    ),
                    PencilStickerButton(
                      glyph: PencilGlyph.overview,
                      label: 'Overview',
                      onPressed: () {},
                    ),
                    const SizedBox(width: 4),
                    PencilStickerButton(
                      glyph: PencilGlyph.settings,
                      label: 'Settings',
                      onPressed: () {},
                    ),
                    const SizedBox(width: 12),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 12, 120, 0),
                  child: PencilTextField(hint: 'Search mugs'),
                ),
                const SizedBox(height: 18),
                _ShelfRow(mugs: mugs.sublist(0, 3), first: 0, badge: true),
                const SizedBox(height: 4),
                _ShelfRow(mugs: mugs.sublist(3), first: 3),
                const SizedBox(height: 8),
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
                      PencilStickerButton(
                        label: 'Star',
                        size: 56,
                        onPressed: () {},
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      PencilChip(
                        label: 'All',
                        selected: _chip,
                        onSelected: (v) => setState(() => _chip = v),
                      ),
                      const SizedBox(width: 8),
                      PencilChip(
                        label: 'Wishlist',
                        index: 1,
                        selected: !_chip,
                        onSelected: (v) => setState(() => _chip = !v),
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
                  // The Norwegian labels: the longest the strip must hold.
                  items: [
                    PencilNavItem(PencilGlyph.mug, stringsNb['tabShelf']!),
                    PencilNavItem(
                      PencilGlyph.wishlistOutline,
                      stringsNb['tabMissing']!,
                    ),
                    PencilNavItem(
                      PencilGlyph.overview,
                      stringsNb['navOverview']!,
                    ),
                    PencilNavItem(
                      PencilGlyph.settings,
                      stringsNb['navSettings']!,
                    ),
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
