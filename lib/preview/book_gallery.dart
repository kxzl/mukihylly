// The book kit gallery: a design tool of the web preview (`#/book`), never
// part of the app. Its sample words are test text, not UI strings.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../data/collection_store.dart';
import '../logic/scene_pick.dart';
import '../theme/app_theme.dart';
import '../ui/book/book.dart';
import '../ui/collection_scope.dart';
import '../ui/icons/pencil_icons.dart';
import '../ui/motion/page_turn.dart';
import '../ui/pencil/pencil.dart';
import '../ui/scene_scope.dart';
import 'popup_gallery.dart';

/// Three book pages in a [BookTurnSwitcher] with index tabs, a ribbon that
/// opens a pushed page, sample pieces and the kit's pop-up pieces
/// ([PopupGallery]). Shoot it with `tools/preview.sh <port> /book`; add
/// `EXTRA="page=1&turn=0&t=0.45"` to freeze a change from page 0 into page
/// 1, `scroll=180` to start scrolled.
class BookGalleryApp extends StatelessWidget {
  const BookGalleryApp({
    super.key,
    required this.dark,
    required this.store,
    required this.session,
    this.reduced = true,
    this.page = 0,
  });

  final bool dark;
  final bool reduced;

  /// The page shown first.
  final int page;

  /// The collection and the scene session, so the wall shows a real scene.
  final CollectionStore store;
  final SceneSession session;

  @override
  Widget build(BuildContext context) => CollectionScope(
    store: store,
    child: SceneScope(
      session: session,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        scrollBehavior: const PaperLiftScrollBehavior(),
        theme: dark ? AppTheme.dark : AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: child!,
        ),
        home: BookGallery(page: page),
      ),
    ),
  );
}

const List<String> _titles = ['Book kit', 'Second page', 'Third page'];
const String _ribbon = 'Settings', _pushed = 'A pushed page';

/// The sample text of printed row [row].
String _rowText(int row) => 'Row ${row + 1}: printed on the floor sheet';

const String _line = 'Printed text lies flat on the page and never stands up.';

/// The gallery's three pages.
class BookGallery extends StatefulWidget {
  const BookGallery({super.key, this.page = 0});

  final int page;

  @override
  State<BookGallery> createState() => _BookGalleryState();
}

class _BookGalleryState extends State<BookGallery> {
  late int _index = widget.page;

  @override
  Widget build(BuildContext context) {
    final tabs = BookTabs(
      selected: _index,
      onSelected: (i) => setState(() => _index = i),
      items: const [
        BookTabItem(PencilGlyph.mug, 'Shelf', PencilTint.lamp),
        BookTabItem(
          PencilGlyph.wishlistOutline,
          'Not yet owned',
          PencilTint.heart,
        ),
        BookTabItem(PencilGlyph.overview, 'Overview', PencilTint.spruce),
      ],
    );
    return BookTurnSwitcher(
      index: _index,
      count: 3,
      builder: (context, i) => BookPage(
        pageKey: 'gallery-$i',
        crease: i == 0 ? BookCrease.tall : BookCrease.short,
        header: BookHeader(
          title: _titles[i],
          signSize: AppTextSizes.headline,
          stringLength: 6,
          ribbon: RibbonBookmark(
            label: _ribbon,
            onPressed: () => Navigator.of(context)
                .push(BookTurnRoute<void>(builder: (_) => const _PushedPage())),
          ),
        ),
        tabs: tabs,
        slivers: [
          const SliverToBoxAdapter(child: _Samples()),
          if (i == 0) const PopupGallery(),
          SliverList.builder(
            itemCount: 12,
            itemBuilder: (context, row) => _PrintedRow(row: row),
          ),
        ],
      ),
    );
  }
}

/// A few standing pieces on the floor: a step with three mugs, a die-cut
/// disc.
class _Samples extends StatelessWidget {
  const _Samples();

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 16, 28, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StandUp(
            depth: BookDepth.floor,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final (color, shape) in [
                  (c.cottage, PencilMugShape.straight),
                  (c.spruce, PencilMugShape.belly),
                  (c.lamp, PencilMugShape.taper),
                ])
                  SizedBox.square(
                    dimension: 64,
                    child: PencilMug(color: color, shape: shape),
                  ),
              ],
            ),
          ),
          const StandUp(depth: BookDepth.floor, child: PencilPlank()),
          const SizedBox(height: 16),
          Row(
            children: [
              StandUp(
                depth: BookDepth.floor,
                order: 1,
                child: SizedBox.square(
                  dimension: 44,
                  child: DieCut(
                    silhouette: (s) => Path()..addOval(Offset.zero & s),
                    child: CustomPaint(
                      painter: _Disc(c.heart),
                      child: const Center(
                        child: PencilIcon(PencilGlyph.wishlistFilled, size: 24),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  _line,
                  style: pencilLabelStyle(context, AppTextSizes.body, c.ink),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Disc extends CustomPainter {
  _Disc(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawOval(Offset.zero & size, Paint()..color = color);

  @override
  bool shouldRepaint(_Disc old) => old.color != color;
}

/// A printed row: a name, a line of meta, a dotted rule.
class _PrintedRow extends StatelessWidget {
  const _PrintedRow({required this.row});

  final int row;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 10, 28, 10),
      child: Text(
        _rowText(row),
        style: pencilLabelStyle(context, AppTextSizes.body, c.ink),
      ),
    );
  }
}

/// A pushed page: low crease, endpaper print, dog-ear back.
class _PushedPage extends StatelessWidget {
  const _PushedPage();

  @override
  Widget build(BuildContext context) => BookPage(
    pageKey: 'gallery-pushed',
    crease: BookCrease.low,
    print: BookPrint.endpaper,
    header: const BookHeader(title: _pushed, back: true),
    slivers: [
      SliverList.builder(
        itemCount: 8,
        itemBuilder: (context, row) => _PrintedRow(row: row),
      ),
    ],
  );
}
