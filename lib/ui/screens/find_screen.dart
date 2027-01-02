import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../data/collection_store.dart';
import '../../logic/mug_search.dart';
import '../../logic/series.dart';
import '../../l10n/l10n.dart';
import '../../models/app_settings.dart';
import '../../models/catalog.dart';
import '../../models/collection_entry.dart';
import '../../models/mug.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../capture_scope.dart';
import '../catalog_scope.dart';
import '../collection_scope.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../routes.dart';
import '../ui_scale.dart';
import '../widgets/add_mug.dart';
import '../widgets/catalog_pending.dart';
import '../widgets/pictures_offer.dart';
import '../widgets/mug_picture.dart';
import '../widgets/sub_page.dart';
import '../widgets/toggle_mark.dart';
import 'missing/dotted_rule.dart';
import 'missing/missing_filters.dart';
import '../widgets/yes_tick.dart';
import '../widgets/unread_card.dart';
import '../widgets/whole_name.dart';

/// Find a mug: one search over the whole catalog that answers "do I have
/// it?" on every row, and takes "I have it" and "I want it" on the spot. What
/// was tapped here can be undone until the page is left.
class FindScreen extends StatefulWidget {
  const FindScreen({super.key});

  @override
  State<FindScreen> createState() => _FindScreenState();
}

/// What a row's mug was before the taps here, and what they made of it.
// [removed] is the entry whose removal was still on offer at the first tap.
typedef _Change = ({
  CollectionEntry? before,
  CollectionEntry? removed,
  CollectionEntry after,
  Mark mark,
});

class _FindScreenState extends State<FindScreen> {
  final TextEditingController _text = TextEditingController();
  final Map<String, _Change> _changes = {};

  /// On the first row of the result.
  final GlobalKey _first = GlobalKey();

  // The result is worked out again only when its inputs change.
  (Catalog, SortOrder, String, String)? _for;
  List<Mug> _sorted = const [];
  List<Mug> _shown = const [];
  List<Mug> _close = const [];
  SeriesHit? _series;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _search(Catalog catalog, SortOrder sort) {
    final query = _text.text.trim();
    final next = (catalog, sort, query, L10n.language);
    final last = _for;
    if (next == last) return;
    if (last == null ||
        !identical(last.$1, catalog) ||
        last.$2 != sort ||
        last.$4 != next.$4) {
      _sorted = sortedMugs(catalog.mugs, sort);
    }
    _for = next;
    _shown = searchMugs(catalog, _sorted, query);
    _series = searchSeries(catalog, query);
    _close = _shown.isEmpty ? closestMugs(catalog, query) : const [];
  }

  /// [context] is under the page, so the note stands on it.
  void _mark(BuildContext context, Mug mug, Mark mark) {
    final store = CollectionScope.storeOf(context);
    final earlier = _changes[mug.id];
    final current = store.value.entryOf(mug.id);
    // What was here before the taps, unless the mug was changed elsewhere
    // since: then Undo must not take that away.
    final again = earlier != null && identical(earlier.after, current);
    final before = again ? earlier.before : current;
    // A mug whose removal is still on offer comes back with the mark, so
    // Undo must give that entry back.
    final removed = again ? earlier.removed : removedByNote(store, mug.id);
    // No slip: the row says it, and a slip would lie over its Undo. The stamp
    // of a round number still comes, on a slip.
    toggleMark(context, mug.id, mark, note: false);
    final after = store.value.entryOf(mug.id);
    // Nothing changed (a session that saves nothing): nothing to undo.
    if (after == null || identical(after, current)) return;
    setState(() {
      _changes[mug.id] = (
        before: before,
        removed: removed,
        after: after,
        mark: mark,
      );
    });
  }

  void _undo(Mug mug) {
    final change = _changes.remove(mug.id);
    if (change == null) return;
    final store = CollectionScope.storeOf(context);
    store.unmark(mug.id);
    final before = change.before ?? change.removed;
    if (before != null) store.restore(mug.id, before);
    setState(() {});
  }

  /// The keyboard's search key: the first mug found comes into view with its
  /// buttons, which large text can leave under the screen's edge.
  void _showFirst() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _first.currentContext;
      if (row == null || !row.mounted) return;
      Scrollable.ensureVisible(
        row,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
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
        if (CollectionScope.storeOf(context).marksUnknown)
          const SliverToBoxAdapter(child: UnreadCard(stays: true)),
        const SliverToBoxAdapter(child: PicturesOffer.find()),
        SliverToBoxAdapter(child: _field(context)),
        if (_series case final series?)
          SliverToBoxAdapter(child: _seriesLine(series)),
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

  /// The way to the page of the series the search names.
  Widget _seriesLine(SeriesHit series) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: PencilButton(
      key: ValueKey('find-series-${series.name}'),
      label: Strings.seeSeries(series.label),
      primary: false,
      maxLines: 4,
      onPressed: () =>
          Navigator.of(context).pushNamed(AppRoutes.series(series.name)),
    ),
  );

  Widget _field(BuildContext context) {
    final roomy = UiScale.isRoomy(context);
    final field = PencilTextField(
      key: const ValueKey('find-search'),
      controller: _text,
      hint: Strings.findHint,
      // With large text the words need the room of the glass.
      icon: roomy ? null : PencilGlyph.search,
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) => _showFirst(),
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
          final last = _changes[mug.id];
          // Only while the mug is as this page left it.
          final change = last != null && identical(last.after, entry)
              ? last
              : null;
          final row = _FindRow(
            key: ValueKey('find-${mug.id}'),
            mug: mug,
            entry: entry,
            known: !CollectionScope.storeOf(context).marksUnknown,
            onOwn: () => _mark(context, mug, Mark.owned),
            onWish: () => _mark(context, mug, Mark.wishlist),
            change: change,
            onUndo: () => _undo(mug),
          );
          return index == 0 ? KeyedSubtree(key: _first, child: row) : row;
        },
      );

  Widget _waysOut(BuildContext context, int total) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        // Also before the camera's download; not on a phone with no camera
        // services, which can never scan.
        if (CaptureScope.of(context) != null)
          PencilButton(
            key: const ValueKey('find-camera'),
            label: Strings.addWithCamera,
            glyph: PencilGlyph.camera,
            primary: false,
            maxLines: 2,
            onPressed: () => openCamera(context),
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
class _FindRow extends StatefulWidget {
  const _FindRow({
    super.key,
    required this.mug,
    required this.entry,
    required this.known,
    required this.onOwn,
    required this.onWish,
    required this.change,
    required this.onUndo,
  });

  final Mug mug;
  final CollectionEntry? entry;

  /// False when the saved mugs could not be read: the row does not say
  /// whether the user has this one.
  final bool known;
  final VoidCallback onOwn;
  final VoidCallback onWish;

  /// What was tapped here and can be taken back, or null.
  final _Change? change;

  final VoidCallback onUndo;

  @override
  State<_FindRow> createState() => _FindRowState();
}

/// One of the three buttons of a row, as focus has to reach it.
class _Spot {
  final GlobalKey key = GlobalKey();
  final FocusNode node = FocusNode();
}

class _FindRowState extends State<_FindRow> {
  static const double _glyph = AppIconSizes.medium;

  /// Whether [label] takes at most two lines, with no word broken, in a
  /// button [width] wide with its glyph beside it.
  bool _fitsBeside(BuildContext context, String label, double width) {
    final room =
        width -
        PencilButton.sides(context, tight: true).horizontal -
        _glyph -
        AppSpacing.s;
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: pencilLabelStyle(
          context,
          AppTextSizes.button,
          context.pencil.colors.ink,
          weight: AppFontWeights.title,
        ),
      ),
      maxLines: 2,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: math.max(0, room));
    final fits =
        !painter.didExceedMaxLines && painter.minIntrinsicWidth <= room;
    painter.dispose();
    return fits;
  }

  final _Spot _have = _Spot(), _want = _Spot(), _back = _Spot();

  /// Runs while a second tap of a double tap could land on the button that
  /// just took the first one's place.
  Timer? _settling;

  @override
  void dispose() {
    _settling?.cancel();
    for (final spot in [_have, _want, _back]) {
      spot.node.dispose();
    }
    super.dispose();
  }

  /// Does [action]. Another button takes the place of the one tapped, so a
  /// screen reader or keyboard user is moved on to [to], on the same row. A
  /// finger is not: that would take the keyboard from the search field. Its
  /// second tap of a double tap does nothing.
  void _act(_Spot from, _Spot to, VoidCallback action) {
    final spoken = MediaQuery.accessibleNavigationOf(context);
    final keys = from.node.hasFocus;
    if (_settling?.isActive ?? false) return;
    action();
    if (!spoken && !keys) {
      _settling = Timer(kDoubleTapTimeout, () {});
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (keys) to.node.requestFocus();
      if (spoken) {
        to.key.currentContext?.findRenderObject()?.sendSemanticsEvent(
          const FocusSemanticEvent(),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final mug = widget.mug;
    final entry = widget.entry;
    final change = widget.change;
    final roomy = UiScale.isRoomy(context);
    final text = Theme.of(context).textTheme;
    final ink = context.pencil.colors.ink;
    final owned = entry?.mark == Mark.owned;
    final wished = entry?.mark == Mark.wishlist;
    final copies = 1 + (entry?.duplicates ?? 0);
    // The buttons and the line below are the ones the mug had before the taps
    // here, so that a tap adds and takes away no height.
    final base = change == null ? entry : change.before;
    final wishedBefore = base?.mark == Mark.wishlist;
    final wishedHere = wished && !wishedBefore;
    final state = owned
        ? (copies > 1 ? Strings.youHaveCount(copies) : Strings.youHaveIt)
        : wishedHere
        ? Strings.onYourWishlist
        : Strings.youDoNotHaveIt;
    final meta = Strings.mugMeta(mug.year, mug.localSeries);
    Widget answerLine(String words, {required bool tick}) => Row(
      spacing: AppSpacing.xs,
      children: [
        if (tick) const YesTick(size: 28),
        Flexible(
          child: Text(
            words,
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
    // As tall as the tallest of the three, so a tap moves nothing below.
    final answer = IndexedStack(
      index: owned
          ? 1
          : wishedHere
          ? 2
          : 0,
      children: [
        answerLine(Strings.youDoNotHaveIt, tick: false),
        answerLine(owned ? state : Strings.youHaveIt, tick: true),
        answerLine(Strings.onYourWishlist, tick: false),
      ],
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.xs,
      children: [
        WholeName(
          mug.localName,
          joints: mug.nameJoints,
          style: pencilLabelStyle(context, AppTextSizes.button, ink),
        ),
        if (meta != null) Text(meta, style: text.bodySmall),
        if (widget.known) answer,
      ],
    );
    Widget button(
      String keyName,
      _Spot spot,
      String label,
      String spoken,
      PencilGlyph? glyph,
      VoidCallback? onPressed, {
      bool primary = false,
    }) => KeyedSubtree(
      key: spot.key,
      child: PencilButton(
        key: ValueKey('$keyName-${mug.id}'),
        focusNode: spot.node,
        label: label,
        semanticLabel: spoken,
        glyph: glyph,
        glyphSize: _glyph,
        primary: primary,
        maxLines: 2,
        tight: glyph != null,
        onPressed: onPressed,
      ),
    );
    // Undo takes the place, and the size, of the button that was tapped.
    Widget slot(Mark mark, Widget mugButton) {
      if (change == null || change.mark != mark) return mugButton;
      return Stack(
        fit: StackFit.passthrough,
        children: [
          Visibility(
            visible: false,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: mugButton,
          ),
          Positioned.fill(
            child: button(
              'undo',
              _back,
              Strings.undo,
              Strings.undoFor(mug.localName),
              null,
              () => _act(
                _back,
                mark == Mark.owned ? _have : _want,
                widget.onUndo,
              ),
            ),
          ),
        ],
      );
    }

    // A button that no longer applies stays in its place, dead.
    final buttons = [
      if (base?.mark != Mark.owned)
        slot(
          Mark.owned,
          button(
            'have',
            _have,
            Strings.iHaveIt,
            Strings.iHaveItFor(mug.localName),
            PencilGlyph.plus,
            owned ? null : () => _act(_have, _back, widget.onOwn),
            primary: true,
          ),
        ),
      if (base == null)
        slot(
          Mark.wishlist,
          button(
            'want',
            _want,
            Strings.iWantIt,
            Strings.iWantItFor(mug.localName),
            PencilGlyph.wishlistOutline,
            owned || wished ? null : () => _act(_want, _back, widget.onWish),
          ),
        ),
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
            label: [mug.localName, ?meta, if (widget.known) state].join(', '),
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
          if (buttons.isNotEmpty)
            if (roomy)
              ...buttons
            else
              // Side by side only where both labels fit: else one above the
              // other, so that no word is cut off.
              LayoutBuilder(
                builder: (context, constraints) {
                  final half = (constraints.maxWidth - AppSpacing.sm) / 2;
                  final fit = [
                    Strings.iHaveIt,
                    Strings.iWantIt,
                  ].every((label) => _fitsBeside(context, label, half));
                  if (!fit) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: AppSpacing.s,
                      children: buttons,
                    );
                  }
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: AppSpacing.sm,
                      children: [for (final b in buttons) Expanded(child: b)],
                    ),
                  );
                },
              ),
          // A tap on "I have it" hides it and keeps its room.
          if (wishedBefore)
            Visibility(
              visible: wished,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: Text(Strings.onYourWishlist, style: text.bodyLarge),
            ),
          const DottedRule(),
        ],
      ),
    );
  }
}
