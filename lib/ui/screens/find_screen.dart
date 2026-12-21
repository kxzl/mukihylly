// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/collection_store.dart';
import '../../logic/mug_search.dart';
import '../../models/app_settings.dart';
import '../../models/catalog.dart';
import '../../models/collection_entry.dart';
import '../../models/mug.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../catalog_scope.dart';
import '../collection_scope.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../routes.dart';
import '../ui_scale.dart';
import '../widgets/catalog_pending.dart';
import '../widgets/mug_picture.dart';
import '../widgets/sub_page.dart';
import '../widgets/toggle_mark.dart';
import 'home_screen.dart';
import 'missing/dotted_rule.dart';
import 'missing/missing_filters.dart';
import 'scan_screen.dart';

/// Find a mug: one search over the whole catalog that answers "do I have
/// it?" on every row, and takes "I have it" and "I want it" on the spot. What
/// was tapped here can be undone until the page is left.
class FindScreen extends StatefulWidget {
  const FindScreen({super.key});

  @override
  State<FindScreen> createState() => _FindScreenState();
}

/// What a row's mug was before the taps here, and what they made of it.
typedef _Change = ({CollectionEntry? before, CollectionEntry after});

class _FindScreenState extends State<FindScreen> {
  final TextEditingController _text = TextEditingController();
  final Map<String, _Change> _changes = {};

  // The result is worked out again only when its inputs change.
  (Catalog, SortOrder, String)? _for;
  List<Mug> _sorted = const [];
  List<Mug> _shown = const [];
  List<Mug> _close = const [];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _search(Catalog catalog, SortOrder sort) {
    final query = _text.text.trim();
    final next = (catalog, sort, query);
    final last = _for;
    if (next == last) return;
    if (last == null || !identical(last.$1, catalog) || last.$2 != sort) {
      _sorted = sortedMugs(catalog.mugs, sort);
    }
    _for = next;
    _shown = searchMugs(catalog, _sorted, query);
    _close = _shown.isEmpty ? closestMugs(catalog, query) : const [];
  }

  /// [context] is under the page, so the note stands on it.
  void _mark(BuildContext context, Mug mug, Mark mark) {
    final store = CollectionScope.storeOf(context);
    final earlier = _changes[mug.id];
    final before = earlier == null
        ? store.value.entryOf(mug.id)
        : earlier.before;
    toggleMark(context, mug.id, mark);
    final after = store.value.entryOf(mug.id);
    if (after == null) return;
    setState(() => _changes[mug.id] = (before: before, after: after));
  }

  void _undo(Mug mug) {
    final change = _changes.remove(mug.id);
    if (change == null) return;
    final store = CollectionScope.storeOf(context);
    store.unmark(mug.id);
    final before = change.before;
    if (before != null) store.restore(mug.id, before);
    setState(() {});
  }

  void _clear() => setState(_text.clear);

  @override
  Widget build(BuildContext context) {
    final state = CatalogScope.of(context);
    final catalog = state.catalog;
    if (catalog == null) {
      return SubPage.slivers(
        title: Strings.findMug,
        slivers: [SliverToBoxAdapter(child: CatalogPending(state: state))],
      );
    }
    final collection = CollectionScope.of(context);
    _search(catalog, collection.settings.sort);
    final query = _text.text.trim();
    final shown = _shown;
    return SubPage.slivers(
      title: Strings.findMug,
      slivers: [
        SliverToBoxAdapter(child: _field(context)),
        if (shown.isEmpty) ...[
          SliverToBoxAdapter(child: _NoMatch(anyClose: _close.isNotEmpty)),
          _rows(_close, collection),
          SliverToBoxAdapter(child: _waysOut(context, catalog.mugs.length)),
        ] else ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
              child: Semantics(
                liveRegion: query.isNotEmpty,
                child: Text(
                  Strings.mugCount(shown.length),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          ),
          _rows(shown, collection),
        ],
      ],
    );
  }

  Widget _field(BuildContext context) {
    final roomy = UiScale.isRoomy(context);
    final field = PencilTextField(
      key: const ValueKey('find-search'),
      controller: _text,
      hint: Strings.findHint,
      // With large text the words need the room of the glass.
      icon: roomy ? null : PencilGlyph.search,
      onChanged: (_) => setState(() {}),
      textInputAction: TextInputAction.search,
    );
    // With large text Clear goes under the field, which needs the width. The
    // field keeps its place in the tree as Clear comes and goes, or it would
    // lose the keyboard at the first letter.
    return Flex(
      direction: roomy ? Axis.vertical : Axis.horizontal,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: roomy
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.center,
      spacing: AppSpacing.s,
      children: [
        if (roomy) field else Expanded(child: field),
        if (_text.text.isNotEmpty)
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: roomy ? UiScale.roomyButtonText : double.infinity,
            child: PencilButton(
              key: const ValueKey('find-clear'),
              label: Strings.findClear,
              primary: false,
              tight: true,
              onPressed: _clear,
            ),
          ),
      ],
    );
  }

  Widget _rows(List<Mug> mugs, CollectionState collection) =>
      SliverList.builder(
        itemCount: mugs.length,
        itemBuilder: (context, index) {
          final mug = mugs[index];
          final entry = collection.entryOf(mug.id);
          final change = _changes[mug.id];
          return _FindRow(
            key: ValueKey('find-${mug.id}'),
            mug: mug,
            entry: entry,
            onOwn: () => _mark(context, mug, Mark.owned),
            onWish: () => _mark(context, mug, Mark.wishlist),
            // Only while the mug is as this page left it.
            onUndo: change != null && identical(change.after, entry)
                ? () => _undo(mug)
                : null,
          );
        },
      );

  Widget _waysOut(BuildContext context, int total) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        if (canScan(context))
          PencilButton(
            key: const ValueKey('find-camera'),
            label: Strings.addWithCamera,
            glyph: PencilGlyph.camera,
            primary: false,
            maxLines: 2,
            onPressed: () => ScanScreen.open(context),
          ),
        PencilButton(
          key: const ValueKey('find-all'),
          label: Strings.seeAllMugs(total),
          primary: false,
          maxLines: 2,
          onPressed: _clear,
        ),
      ],
    ),
  );
}

class _NoMatch extends StatelessWidget {
  const _NoMatch({required this.anyClose});

  final bool anyClose;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.m),
      child: Semantics(
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.s,
          children: [
            Text(
              Strings.noSuchMug,
              style: pencilLabelStyle(
                context,
                AppTextSizes.title,
                context.pencil.colors.ink,
                weight: AppFontWeights.title,
              ),
            ),
            Text(Strings.tryShorter, style: text.bodyLarge),
            if (anyClose) Text(Strings.closeNames, style: text.bodyLarge),
          ],
        ),
      ),
    );
  }
}

/// One mug: picture, name, series and whether you have it, with the buttons
/// that change that under it. A tap on the picture or the words opens it.
class _FindRow extends StatelessWidget {
  const _FindRow({
    super.key,
    required this.mug,
    required this.entry,
    required this.onOwn,
    required this.onWish,
    required this.onUndo,
  });

  final Mug mug;
  final CollectionEntry? entry;
  final VoidCallback onOwn;
  final VoidCallback onWish;

  /// Takes back what was tapped here, or null.
  final VoidCallback? onUndo;

  static const double _glyph = AppIconSizes.medium;

  @override
  Widget build(BuildContext context) {
    final roomy = UiScale.isRoomy(context);
    final text = Theme.of(context).textTheme;
    final ink = context.pencil.colors.ink;
    final owned = entry?.mark == Mark.owned;
    final wished = entry?.mark == Mark.wishlist;
    final copies = 1 + (entry?.duplicates ?? 0);
    final state = owned
        ? (copies > 1 ? Strings.youHaveCount(copies) : Strings.youHaveIt)
        : Strings.youDoNotHaveIt;
    final meta = Strings.mugMeta(mug.year, mug.localSeries);
    final answer = Row(
      spacing: AppSpacing.xs,
      children: [
        if (owned)
          SizedBox.square(
            dimension: 28,
            child: CustomPaint(
              painter: _YesPainter(
                context.pencil.colors.spruce,
                context.pencil.colors.paper,
              ),
            ),
          ),
        Flexible(
          child: Text(
            state,
            style: pencilLabelStyle(
              context,
              AppTextSizes.bodyLarge,
              ink,
              weight: AppFontWeights.title,
            ),
          ),
        ),
      ],
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.xs,
      children: [
        Text(
          mug.localName,
          style: pencilLabelStyle(context, AppTextSizes.button, ink),
        ),
        if (meta != null) Text(meta, style: text.bodySmall),
        answer,
      ],
    );
    PencilButton button(
      String keyName,
      String label,
      PencilGlyph glyph,
      VoidCallback onPressed, {
      bool primary = false,
    }) => PencilButton(
      key: ValueKey('$keyName-${mug.id}'),
      label: label,
      glyph: glyph,
      glyphSize: _glyph,
      primary: primary,
      maxLines: 2,
      tight: true,
      onPressed: onPressed,
    );
    final buttons = [
      if (!owned)
        button('have', Strings.iHaveIt, PencilGlyph.plus, onOwn, primary: true),
      if (!owned && !wished)
        button('want', Strings.iWantIt, PencilGlyph.wishlistOutline, onWish),
    ];
    void open() => AppRoutes.openMug(context, mug.id);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.s,
        children: [
          Semantics(
            button: true,
            label: [mug.localName, ?meta, state].join(', '),
            excludeSemantics: true,
            onTap: open,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: open,
              // With large text the picture comes first and the words have
              // the width under it.
              child: Flex(
                direction: roomy ? Axis.vertical : Axis.horizontal,
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: roomy
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.center,
                spacing: AppSpacing.sm,
                children: [
                  SizedBox.square(
                    dimension: HomeBookTokens.missingMug,
                    child: MugPicture(
                      mug: mug,
                      size: HomeBookTokens.missingMug,
                      dieCut: true,
                      colour: true,
                    ),
                  ),
                  if (roomy) words else Expanded(child: words),
                ],
              ),
            ),
          ),
          if (wished) Text(Strings.onYourWishlist, style: text.bodyLarge),
          if (buttons.isNotEmpty)
            if (roomy)
              ...buttons
            else
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.sm,
                  children: [for (final b in buttons) Expanded(child: b)],
                ),
              ),
          if (onUndo != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: PencilButton(
                key: ValueKey('undo-${mug.id}'),
                label: Strings.undo,
                primary: false,
                onPressed: onUndo,
              ),
            ),
          const DottedRule(),
        ],
      ),
    );
  }
}

/// The tick of "You have it": a paper tick on a green disc.
class _YesPainter extends CustomPainter {
  _YesPainter(this.disc, this.tick);

  final Color disc;
  final Color tick;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawCircle(size.center(Offset.zero), w / 2, Paint()..color = disc);
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.25, h * 0.52)
        ..lineTo(w * 0.43, h * 0.69)
        ..lineTo(w * 0.75, h * 0.34),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.13
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = tick,
    );
  }

  @override
  bool shouldRepaint(_YesPainter old) => old.disc != disc || old.tick != tick;
}
