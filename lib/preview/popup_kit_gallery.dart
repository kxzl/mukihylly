// The pop-up kit pieces of package B2 on two phone pages, a design tool of the
// web preview: never part of the app. Its sample words are test text, not UI
// strings.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../ui/pencil/pencil.dart';
import '../ui/pencil/pencil_painters.dart';

/// A flat cast shadow under [child]: the silhouette of [painter] offset by
/// the shadow offset, filled in the shadow ink, never blurred (what a
/// `StandUp` does under a piece of the page).
class GalleryCast extends StatelessWidget {
  const GalleryCast({super.key, required this.painter, required this.child});

  final PencilPiecePainter painter;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _CastPainter(painter, context.pencil), child: child);
}

class _CastPainter extends CustomPainter {
  _CastPainter(this.piece, this.style);

  final PencilPiecePainter piece;
  final PencilStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final path = piece.silhouetteAt(size);
    if (path == null) return;
    canvas.drawPath(
      path.shift(PencilPopUp.shadowOffset),
      Paint()..color = style.shadowInk,
    );
  }

  @override
  bool shouldRepaint(_CastPainter old) => old.piece.cacheKey != piece.cacheKey;
}

/// The two gallery pages in the theme of [dark].
class PopupKitGalleryApp extends StatelessWidget {
  const PopupKitGalleryApp({
    super.key,
    required this.dark,
    this.page = 1,
    this.reduced = true,
  });

  final bool dark;
  final int page;
  final bool reduced;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: dark ? AppTheme.dark : AppTheme.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
      child: child!,
    ),
    home: Scaffold(
      body: page == 2 ? const PopupKitGallery2() : const PopupKitGallery(),
    ),
  );
}

const String _label = 'Printed text on the page';

Widget _heading(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
  child: Text(
    text,
    style: pencilLabelStyle(context, 14, context.pencil.colors.inkSoft),
  ),
);

/// Page 1 on its own: [PopupKitSections] on paper with the floor print.
class PopupKitGallery extends StatelessWidget {
  const PopupKitGallery({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.pencil.colors.paper,
    child: _PrintSheet(
      kind: PencilPrintKind.floor,
      child: const SafeArea(
        child: SingleChildScrollView(
          physics: NeverScrollableScrollPhysics(),
          child: PopupKitSections(),
        ),
      ),
    ),
  );
}

/// Die-cut mugs on V-fold steps, photo prints, tab chips, pull-tabs and
/// slips, for the floor of a page (the `#/book` gallery lists them as
/// slivers, see `PopupGallery`).
class PopupKitSections extends StatefulWidget {
  const PopupKitSections({super.key});

  @override
  State<PopupKitSections> createState() => _PopupKitSectionsState();
}

class _PopupKitSectionsState extends State<PopupKitSections> {
  int _chip = 0;
  bool _owned = true;
  final TextEditingController _note = TextEditingController(text: _label);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final c = style.colors;
    final looks = [
      (c.cottage, PencilMugShape.straight, PencilMugPattern.band),
      (c.lavender, PencilMugShape.belly, PencilMugPattern.plain),
      (c.spruce, PencilMugShape.taper, PencilMugPattern.dots),
      (c.heart, PencilMugShape.belly, PencilMugPattern.stripe),
      (c.lamp, PencilMugShape.straight, PencilMugPattern.plain),
      (c.pencil, PencilMugShape.taper, PencilMugPattern.band),
    ];
    const mug = 104.0;
    Widget stepRow(List<int> which, int seed) => SizedBox(
      height: mug + 14,
      child: Stack(
        children: [
          Positioned(
            left: 12,
            right: 12,
            bottom: 0,
            child: GalleryCast(
              painter: StepPainter(style, seed: seed),
              child: PencilPlank(step: true, seed: seed),
            ),
          ),
          Positioned.fill(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final i in which)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SizedBox.square(
                      dimension: mug,
                      child: GalleryCast(
                        painter: MugPainter(
                          style,
                          shape: looks[i].$2,
                          color: looks[i].$1,
                          pattern: looks[i].$3,
                          patternColor: looks[i].$1 == c.lamp
                              ? c.cream
                              : c.lamp,
                          dieCut: true,
                        ),
                        child: PencilMug(
                          color: looks[i].$1,
                          shape: looks[i].$2,
                          pattern: looks[i].$3,
                          dieCut: true,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, 'Die-cut mugs on V-fold steps'),
        stepRow(const [0, 1, 2], 5),
        const SizedBox(height: 4),
        stepRow(const [3, 4, 5], 6),
        _heading(context, 'Photo on a small white print'),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final (i, col) in [c.lavender, c.spruce, c.heart].indexed)
              GalleryCast(
                painter: MugPrintPainter(style),
                child: PencilMugPrint(
                  size: 72 + i * 8,
                  child: ColoredBox(color: col.withValues(alpha: 0.6)),
                ),
              ),
          ],
        ),
        _heading(context, 'Tab chips: chosen stands, others are printed'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              for (final (i, l) in ['Name', 'Year', 'Series'].indexed)
                PencilChip(
                  label: l,
                  index: i,
                  selected: _chip == i,
                  onSelected: (_) => setState(() => _chip = i),
                ),
            ],
          ),
        ),
        _heading(context, 'Pull-tabs: primary stands, secondary printed'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: PencilButton(
                  label: 'Owned',
                  pullTab: true,
                  onPressed: () => setState(() => _owned = !_owned),
                  primary: _owned,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: PencilButton(
                  label: 'Wishlist',
                  pullTab: true,
                  primary: false,
                  index: 1,
                  glyph: null,
                  onPressed: () {},
                ),
              ),
            ],
          ),
        ),
        _heading(context, 'Slips with two slot lines'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              const PencilTextField(slip: true, hint: 'Search mugs'),
              const SizedBox(height: 10),
              PencilTextField(slip: true, icon: null, controller: _note),
            ],
          ),
        ),
      ],
    );
  }
}

/// Page 2 on its own: [PopupKitSections2] on paper.
class PopupKitGallery2 extends StatelessWidget {
  const PopupKitGallery2({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.pencil.colors.paper,
    child: const SafeArea(
      child: SingleChildScrollView(
        physics: NeverScrollableScrollPhysics(),
        child: PopupKitSections2(),
      ),
    ),
  );
}

/// Critters, frame trees and the endpaper print, for the floor of a page.
class PopupKitSections2 extends StatelessWidget {
  const PopupKitSections2({super.key});

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final c = style.colors;
    Widget critter(PencilCritterKind k) => GalleryCast(
      painter: CritterPainter(style, kind: k),
      child: PencilCritter(k),
    );
    Widget tree(PencilTreeKind k, double h) => GalleryCast(
      painter: TreePainter(style, kind: k),
      child: PencilFrameTree(kind: k, height: h),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, 'Critters'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              critter(PencilCritterKind.catSleeping),
              critter(PencilCritterKind.catSitting),
              critter(PencilCritterKind.bird),
              critter(PencilCritterKind.birdHop),
            ],
          ),
        ),
        _heading(context, 'Frame trees'),
        SizedBox(
          height: 300,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                tree(PencilTreeKind.birch, 290),
                tree(PencilTreeKind.spruce, 230),
                tree(PencilTreeKind.birch, 180),
                tree(PencilTreeKind.spruce, 290),
              ],
            ),
          ),
        ),
        _heading(context, 'Endpaper print under printed text'),
        SizedBox(
          height: 170,
          child: _PrintSheet(
            kind: PencilPrintKind.endpaper,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(_label, style: pencilLabelStyle(context, 16, c.ink)),
                  PencilChip(
                    label: 'Light',
                    selected: true,
                    onSelected: (_) {},
                  ),
                  PencilChip(
                    label: 'Dark',
                    selected: false,
                    onSelected: (_) {},
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A print sheet: the print of [kind] behind [child].
class _PrintSheet extends StatelessWidget {
  const _PrintSheet({required this.kind, this.child});

  final PencilPrintKind kind;
  final Widget? child;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _PrintPainter(context.pencil, kind), child: child);
}

class _PrintPainter extends CustomPainter {
  const _PrintPainter(this.style, this.kind);

  final PencilStyle style;
  final PencilPrintKind kind;

  @override
  void paint(Canvas canvas, Size size) =>
      PencilPrint.paint(canvas, Offset.zero & size, kind, style);

  @override
  bool shouldRepaint(_PrintPainter old) =>
      old.style != style || old.kind != kind;
}
