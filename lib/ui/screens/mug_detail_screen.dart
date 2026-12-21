import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/scene_art_source.dart';
import '../../models/app_settings.dart';
import '../../models/collection_entry.dart';
import '../../models/eur_rates.dart';
import '../../models/mug.dart';
import '../../models/owned_since.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../catalog_scope.dart';
import '../capture_scope.dart';
import '../collection_scope.dart';
import '../book/book.dart';
import '../motion/motion.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../pencil/pencil_painters.dart' show FieldPainter;
import '../scene/scene_backdrop.dart';
import '../scene_scope.dart';
import '../ui_scale.dart';
import '../widgets/copies_tower.dart';
import '../widgets/catalog_pending.dart';
import '../widgets/mug_picture.dart';
import '../widgets/toggle_mark.dart';
import 'my_photo_screen.dart';
import 'owned_since_sheet.dart';
import 'overview/overview_stats.dart';
import 'overview/printed.dart';

/// The detail screen of one mug, found in the catalog by [mugId]: the pop-up
/// spread of the book (owner decision D1, crease at half the page). On the
/// stage over the crease the big mug stands between two framing trees, with a
/// curl of steam; everything else is printed on the floor: kind and
/// availability, the Owned and Wishlist pull-tabs (the chosen one stands),
/// the facts between pencil rules, the value and note slips, the copies
/// stepper. The dog-ear corner is Back.
///
/// The big mug is the [MugHero] the shelf card flies into
/// (`MugFlightRoute`): it does not stand up with the page, so the flight
/// lands on its resting rectangle. At large text sizes the wall is only the
/// header band, and the mug takes the top of the floor instead.
class MugDetailScreen extends StatelessWidget {
  const MugDetailScreen({super.key, required this.mugId});

  final String mugId;

  /// Where a bird may land on the mug's handle.
  static const BookGagSpot handleSpot = BookGagSpot('handle');

  @override
  Widget build(BuildContext context) {
    final state = CatalogScope.of(context);
    final catalog = state.catalog;
    // The sign carries the mug's name once the mug is found; the generic
    // "Mug" stays for the loading, error and not-found pages.
    String title = Strings.detailTitle;
    Mug? mug;
    Widget? message;
    if (catalog == null) {
      message = CatalogPending(state: state);
    } else {
      mug = catalog.mugs.where((m) => m.id == mugId).firstOrNull;
      if (mug == null) {
        message = Center(child: Text(Strings.mugNotFound));
      } else {
        title = mug.localName;
      }
    }
    final header = BookHeader(title: title, back: true);
    if (mug == null) {
      return BookPage(
        pageKey: 'mug:$mugId',
        crease: BookCrease.low,
        header: header,
        slivers: [SliverFillRemaining(hasScrollBody: false, child: message)],
      );
    }
    final large = UiScale.textFactorOf(context) >= BookTokens.largeTextScale;
    return BookPage(
      pageKey: 'mug:$mugId',
      crease: BookCrease.spread,
      header: header,
      gagSpots: const [handleSpot],
      wallProps: [if (!large) _MugStage(mug: mug)],
      slivers: [
        SliverPadding(
          padding: printedSides(top: AppSpacing.m),
          sliver: SliverToBoxAdapter(
            child: _MugFloor(mug: mug, mugOnFloor: large),
          ),
        ),
      ],
    );
  }
}

/// The tree that goes with the scene [context] shows: birch for the pencil
/// scenes, spruce for the ink ones (birch when there is no scene, as in a
/// widget test).
PencilTreeKind _treeKind(BuildContext context) {
  if (!SceneBackdrop.canShow(context)) return PencilTreeKind.birch;
  final settings = CollectionScope.of(context).settings;
  final style = SceneScope.of(context).current(settings).style;
  return style == SceneStyleSet.ink
      ? PencilTreeKind.spruce
      : PencilTreeKind.birch;
}

/// The big mug as the Hero the shelf card lands on: the user's own photo,
/// else the catalog picture, else the same cut-paper mug the shelf draws, so
/// the flight lands on the picture it lifted.
class _BigMug extends StatelessWidget {
  const _BigMug({required this.mug, required this.size});

  final Mug mug;
  final double size;

  @override
  Widget build(BuildContext context) {
    final entry = CollectionScope.of(context).entryOf(mug.id);
    // The die-cut mug (owner decision D7) stands on the foot of its box. It
    // is not in a StandUp: the Hero lands on its resting rectangle.
    return MarkHop(
      active: entry?.mark == Mark.owned,
      child: MugHero(
        mugId: mug.id,
        spot: MugHeroSpot.page,
        child: MugPicture(mug: mug, size: size, dieCut: true),
      ),
    );
  }
}

/// How far a frame tree runs off the edge of its page, in dp.
const double _treeBleed = 10;

/// The two trees that frame the spread, [height] high. An open scene
/// ([SceneArt.open]) is drawn to the page edges and frames itself: it gets
/// none. A scene without art, or whose art still loads, keeps them.
class _FrameTrees extends StatelessWidget {
  const _FrameTrees({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final trees = _trees(_treeKind(context));
    if (!SceneBackdrop.canShow(context)) return trees;
    final settings = CollectionScope.of(context).settings;
    final id = SceneScope.of(context).current(settings).id;
    final bundle = DefaultAssetBundle.of(context);
    return FutureBuilder(
      future: loadSceneArt(bundle),
      initialData: loadedSceneArt(bundle),
      builder: (context, snapshot) =>
          sceneArtOf(snapshot.data, id)?.day.open ?? false
          ? const SizedBox.shrink()
          : trees,
    );
  }

  Widget _trees(PencilTreeKind kind) {
    final tree = StandUp(
      depth: BookDepth.mid,
      child: PencilFrameTree(kind: kind, height: height),
    );
    // Each tree runs a little off the edge of its page, so the pair frames
    // the spread as in a pop-up book.
    return Stack(
      children: [
        Positioned(left: -_treeBleed, bottom: 0, child: tree),
        Positioned(right: -_treeBleed, bottom: 0, child: tree),
      ],
    );
  }
}

/// The stage over the crease: two framing trees (not for an open scene), the
/// big mug on the crease and a curl of steam over it. A wall prop of the page: it fills the room
/// from the top of the page to the crease and everything stands on its bottom
/// edge.
class _MugStage extends StatelessWidget {
  const _MugStage({required this.mug});

  final Mug mug;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final band = top + BookTokens.headerGuess + BookTokens.headerBandGap;
    return LayoutBuilder(
      builder: (context, box) {
        final room = box.maxHeight - band;
        // The mug and its steam come first; a short stage makes the mug
        // smaller rather than letting it run into the sign.
        final size = math.min(
          DetailBookTokens.mugSize,
          math.max(0.0, room - DetailBookTokens.steamRoom),
        );
        final tree = math.min(
          DetailBookTokens.treeMaxHeight,
          math.max(0.0, box.maxHeight - band),
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            _FrameTrees(height: tree),
            if (size > 0)
              Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox.square(
                  dimension: size,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: _BigMug(mug: mug, size: size),
                      ),
                      Positioned(
                        left: size * 0.5 - PencilTokens.steamSize.width / 2,
                        bottom: size,
                        child: const StandUp(
                          depth: BookDepth.floor,
                          child: IgnorePointer(child: PencilDoodle.steam()),
                        ),
                      ),
                      Positioned(
                        right: -size * 0.1,
                        top: size * 0.22,
                        child: const BookGag(
                          spot: MugDetailScreen.handleSpot,
                          child: StandUp(
                            depth: BookDepth.floor,
                            child: PencilCritter(PencilCritterKind.bird),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Everything under the crease, printed on the floor sheet.
class _MugFloor extends StatelessWidget {
  const _MugFloor({required this.mug, required this.mugOnFloor});

  final Mug mug;

  /// Large text: the stage has no room, so the mug sits on the floor.
  final bool mugOnFloor;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final collection = CollectionScope.of(context);
    final entry = collection.entryOf(mug.id);
    final currency = collection.settings.currency;
    final year = mug.year;
    final series = mug.localSeries;
    final rates = CatalogScope.ratesOf(context);
    final guide = mugGuideText(mug, currency, rates);
    final mid = guideMiddleEur(mug.valueHint, rates);
    final rows = <Widget>[
      if (year != null) _Fact(Strings.detailYear, '$year'),
      if (series != null) _Fact(Strings.detailSeries, series),
      if (guide != null) _Fact(Strings.detailGuide, guide),
      if (entry != null && entry.mark == Mark.owned) ...[
        _ValueField(
          key: ValueKey('value-${mug.id}'),
          mugId: mug.id,
          stored: entry.value,
          storedCurrency: entry.currency,
          displayCurrency: currency,
          guideEur: mid,
          rates: rates,
        ),
        _CopiesStepper(
          key: ValueKey('copies-${mug.id}'),
          mugId: mug.id,
          count: entry.duplicates,
        ),
      ],
      if (entry != null) ...[
        _NoteField(
          key: ValueKey('note-${mug.id}'),
          mugId: mug.id,
          stored: entry.note,
        ),
        if (entry.mark == Mark.owned)
          _OwnedSinceRow(
            key: ValueKey('owned-since-${mug.id}'),
            mugId: mug.id,
            entry: entry,
          )
        else
          _Fact(Strings.detailAdded, Strings.date(entry.added)),
      ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (mugOnFloor)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.m),
            child: Center(
              child: _BigMug(mug: mug, size: DetailBookTokens.mugSize),
            ),
          ),
        _KindLine(mug: mug),
        if (mug.localDescription case final description?) ...[
          const SizedBox(height: AppSpacing.s),
          Text(description, style: text.bodyMedium),
        ],
        const SizedBox(height: AppSpacing.m),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.m,
          children: [
            _MarkButtons(mugId: mug.id, mark: entry?.mark),
            if (entry != null &&
                entry.mark == Mark.owned &&
                CaptureScope.of(context) != null)
              _PhotoButtons(mugId: mug.id, hasPhoto: entry.photo != null),
          ],
        ),
        if (rows.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.m),
          const PrintedRule(),
          for (final row in rows) ...[
            Padding(
              padding: const EdgeInsets.symmetric(
                vertical: AppSpacing.sm - DetailBookTokens.rowAir,
              ),
              child: row,
            ),
            const PrintedRule(),
          ],
        ],
        if (guide != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.m),
            child: Text(Strings.guideNote, style: text.bodySmall),
          ),
      ],
    );
  }
}

/// The edition and the availability, printed under the mug on one line. A
/// retired mug is the one state worth a mark: a lamp dot before the year, and
/// the text in bold, so the state is not carried by colour alone.
class _KindLine extends StatelessWidget {
  const _KindLine({required this.mug});

  final Mug mug;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    final style = printedTitle(context);
    final retired = mug.retired;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.m,
      runSpacing: AppSpacing.xs,
      children: [
        Text(Strings.edition(mug.edition), style: style),
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.xs + 2,
          children: [
            if (retired != null)
              ExcludeSemantics(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.lamp,
                    border: Border.all(color: c.pencil),
                  ),
                  child: const SizedBox.square(
                    dimension: DetailBookTokens.retiredDot,
                  ),
                ),
              ),
            Flexible(
              child: Text(
                retired == null ? Strings.inShops : Strings.retiredIn(retired),
                style: retired == null
                    ? printedMeta(context)
                    : style.copyWith(fontWeight: AppFontWeights.title),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// True when the text is large enough that a row of two buttons or a label
/// beside a field no longer fits: the pieces stack instead.
bool _stack(BuildContext context) =>
    UiScale.textFactorOf(context) > BookTokens.stackTextScale;

/// One row of the facts card: a label (with an optional hint under it) on the
/// left and its value or control on the right. A large text size stacks the
/// two, so nothing is squeezed. Every row of the card is built from this, so
/// the labels and values line up the same way.
class _FactRow extends StatelessWidget {
  const _FactRow({
    required this.label,
    this.hint,
    this.extra,
    required this.trailing,
    this.spoken = true,
  });

  final String label;
  final String? hint;

  /// A line under the hint, such as a value's conversion.
  final String? extra;
  final Widget trailing;

  /// False when [trailing] says the label itself (a text field), so a screen
  /// reader does not read it twice.
  final bool spoken;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final hint = this.hint;
    final extra = this.extra;
    final names = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: text.labelLarge),
        if (hint != null) Text(hint, style: text.bodySmall),
      ],
    );
    final labels = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        spoken ? names : ExcludeSemantics(child: names),
        if (extra != null)
          Text(
            extra,
            key: const ValueKey('value-converted'),
            style: text.bodyMedium,
          ),
      ],
    );
    if (_stack(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.xs,
        children: [labels, trailing],
      );
    }
    return Row(
      spacing: AppSpacing.s,
      children: [
        Expanded(child: labels),
        trailing,
      ],
    );
  }
}

/// A read-only fact: the label and its value, the value in the body style.
class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return _FactRow(
      label: label,
      trailing: _stack(context)
          ? Text(value, style: text.bodyLarge)
          : Flexible(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Text(
                  value,
                  style: text.bodyLarge,
                  textAlign: TextAlign.end,
                ),
              ),
            ),
    );
  }
}

/// When the user got an owned mug: the label "Owned" and the date, the year
/// ("Since 2015") or "Date not known", and a Change button under it. A tap on
/// the row opens the sheet too. The day added in the app is never touched.
class _OwnedSinceRow extends StatelessWidget {
  const _OwnedSinceRow({super.key, required this.mugId, required this.entry});

  final String mugId;
  final CollectionEntry entry;

  /// The text of [since]: an app date and an exact date print as a day.
  static String text(OwnedSince since, DateTime added) => switch (since.kind) {
    OwnedSinceKind.app => Strings.date(added),
    OwnedSinceKind.exact => Strings.date(since.date!),
    OwnedSinceKind.year => Strings.ownedSinceYear(since.year!),
    OwnedSinceKind.unknown => Strings.ownedDateUnknown,
  };

  Future<void> _edit(BuildContext context) async {
    final store = CollectionScope.storeOf(context);
    final now = DateTime.now();
    final chosen = await showOwnedSinceSheet(
      context,
      current: entry.since,
      added: entry.added,
      today: DateTime(now.year, now.month, now.day),
    );
    if (chosen != null) store.setOwnedSince(mugId, chosen);
  }

  @override
  Widget build(BuildContext context) {
    final value = text(entry.since, entry.added);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s,
      children: [
        GestureDetector(
          key: const ValueKey('owned-since-row'),
          behavior: HitTestBehavior.opaque,
          // The Change button below is the way for a screen reader.
          excludeFromSemantics: true,
          onTap: () => _edit(context),
          child: _Fact(Strings.ownedLabel, value),
        ),
        PencilButton(
          key: const ValueKey('owned-since-edit'),
          index: 4,
          primary: false,
          onPressed: () => _edit(context),
          label: Strings.ownedChange,
        ),
      ],
    );
  }
}

/// Owned and Wishlist as two pull-tabs: a tap sets the mark, a tap on the
/// chosen one removes it. The chosen one stands (washed, with its shadow), the
/// other is printed on the page.
class _MarkButtons extends StatelessWidget {
  const _MarkButtons({required this.mugId, required this.mark});

  final String mugId;
  final Mark? mark;

  @override
  Widget build(BuildContext context) {
    final owned = mark == Mark.owned;
    final wished = mark == Mark.wishlist;
    final buttons = [
      _MarkTab(
        key: const ValueKey('mark-owned'),
        selected: owned,
        order: 0,
        label: Strings.markOwned,
        onPressed: () => toggleMark(context, mugId, Mark.owned),
      ),
      // The stars play once when a tap fills the heart (decision N).
      PencilStarBurst(
        filled: wished,
        child: _MarkTab(
          key: const ValueKey('mark-wishlist'),
          selected: wished,
          order: 1,
          label: Strings.markWishlist,
          glyph: wished
              ? PencilGlyph.wishlistFilled
              : PencilGlyph.wishlistOutline,
          onPressed: () => toggleMark(context, mugId, Mark.wishlist),
        ),
      ),
    ];
    return Semantics(
      container: true,
      label: Strings.detailMark,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cell = (constraints.maxWidth - _markGap) / 2;
          final fits =
              !_stack(context) &&
              _markWidth(context, Strings.markOwned, false) <= cell &&
              _markWidth(context, Strings.markWishlist, true) <= cell;
          return fits
              ? Row(
                  spacing: _markGap,
                  children: [for (final b in buttons) Expanded(child: b)],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.s,
                  children: buttons,
                );
        },
      ),
    );
  }

  /// The gap between the two buttons side by side.
  static const double _markGap = AppSpacing.m;

  /// The width a button needs to show [label] whole: the text, the heart if
  /// there is one, and the paper band and calm area at both ends. A button
  /// never ellipsizes its label, so when this does not fit the buttons stack.
  static double _markWidth(BuildContext context, String label, bool glyph) {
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
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width +
        (glyph ? PencilTokens.buttonGlyph + AppSpacing.xs + 2 : 0) +
        2 *
            (PencilTokens.buttonBand +
                PencilTokens.calmSide +
                AppSpacing.m +
                PencilPopUp.slotWidth);
  }
}

/// One mark as a pull-tab (owner decision D7): the chosen one stands (washed,
/// in a [StandUp] with its flat shadow), the other is printed on the page
/// (dashed outline, no shadow). A tap on either flips it.
class _MarkTab extends StatelessWidget {
  const _MarkTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
    required this.order,
    this.glyph,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;
  final int order;
  final PencilGlyph? glyph;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: StandUp(
        depth: BookDepth.floor,
        order: order,
        shadow: selected ? const PaperShadow.cut() : const PaperShadow.none(),
        child: PencilButton(
          label: label,
          index: order,
          primary: selected,
          pullTab: true,
          glyph: glyph,
          onPressed: onPressed,
        ),
      ),
    );
  }
}

/// "Add my photo" (or "Retake my photo") and, when there is a photo, "Remove my
/// photo" with a confirm. Only for owned mugs.
class _PhotoButtons extends StatelessWidget {
  const _PhotoButtons({required this.mugId, required this.hasPhoto});

  final String mugId;
  final bool hasPhoto;

  Future<void> _remove(BuildContext context) async {
    final store = CollectionScope.storeOf(context);
    final photos = CaptureScope.of(context)?.photos;
    final confirmed = await showPencilConfirm(
      context,
      title: Strings.photoRemoveTitle,
      message: Strings.photoRemoveBody,
      confirmLabel: Strings.photoRemoveConfirm,
      cancelLabel: Strings.photoCancel,
    );
    if (!confirmed) return;
    store.clearPhoto(mugId);
    // The file goes only once the saved collection no longer points at it: a
    // kill in between must not leave a link to a deleted file. If the save
    // fails the file stays (it is removed with the mark, or by a later
    // removal).
    if (await store.flushChecked()) await photos?.delete(mugId);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s,
      children: [
        PencilButton(
          key: const ValueKey('photo-add'),
          index: 2,
          primary: false,
          onPressed: () => MyPhotoScreen.open(context, mugId),
          label: hasPhoto ? Strings.photoReplace : Strings.photoAdd,
        ),
        if (hasPhoto)
          PencilButton(
            key: const ValueKey('photo-remove'),
            index: 3,
            primary: false,
            onPressed: () => _remove(context),
            label: Strings.photoRemove,
          ),
      ],
    );
  }
}

/// A text field on the white paper slip of the pop-up book (`FieldPainter`
/// with `slip: true`, two slot lines). `PencilTextField(slip: true)` is one
/// line with no keyboard type, so the value and the note are built here from
/// the same painter: a real [TextField] with no border of its own, the hint
/// as plain text behind it while it is empty (Material's hint fades through
/// an opacity layer). [fieldKey] goes on the [TextField].
class _SlipField extends StatefulWidget {
  const _SlipField({
    required this.fieldKey,
    required this.controller,
    required this.onChanged,
    required this.label,
    this.help,
    this.hint,
    this.suffix,
    this.keyboardType,
    this.inputFormatters,
    this.textAlign = TextAlign.start,
    this.textCapitalization = TextCapitalization.none,
    this.minLines,
    this.maxLines = 1,
    this.index = 0,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  /// What a screen reader says for the field (the row label printed beside
  /// it is a separate text, so the field cannot borrow it).
  final String label;

  /// A second sentence for a screen reader, after [label].
  final String? help;
  final String? hint;

  /// The currency code after the number.
  final String? suffix;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextAlign textAlign;
  final TextCapitalization textCapitalization;
  final int? minLines;
  final int? maxLines;
  final int index;

  @override
  State<_SlipField> createState() => _SlipFieldState();
}

class _SlipFieldState extends State<_SlipField> {
  /// Room above and below the text inside the field (a 48 dp box for one
  /// line of field text).
  static const double _pad = 12;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    final hint = widget.hint;
    final suffix = widget.suffix;
    final end = widget.textAlign == TextAlign.end;
    TextStyle style(Color color) => pencilLabelStyle(
      context,
      AppTextSizes.field,
      color,
      weight: AppFontWeights.body,
    );
    return CustomPaint(
      painter: FieldPainter(
        context.pencil,
        seed: 2 + pencilHash(widget.index) % 8,
        slip: true,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m + PencilPopUp.slipSlot,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.tap),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.s,
            children: [
              Expanded(
                child: MergeSemantics(
                  child: Semantics(
                    label: widget.label,
                    hint: widget.help,
                    child: Stack(
                      alignment: end
                          ? AlignmentDirectional.topEnd
                          : AlignmentDirectional.topStart,
                      children: [
                        if (hint != null)
                          ListenableBuilder(
                            listenable: widget.controller,
                            builder: (context, _) =>
                                widget.controller.text.isEmpty
                                ? Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: _pad,
                                    ),
                                    child: Text(
                                      hint,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: style(c.inkSoft),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        // The field's own box is the tap target, so the
                        // padding sits inside it: 48 dp tall at least.
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: AppSizes.tap,
                          ),
                          child: TextField(
                            key: widget.fieldKey,
                            controller: widget.controller,
                            onChanged: widget.onChanged,
                            keyboardType: widget.keyboardType,
                            inputFormatters: widget.inputFormatters,
                            textAlign: widget.textAlign,
                            textCapitalization: widget.textCapitalization,
                            minLines: widget.minLines,
                            maxLines: widget.maxLines,
                            style: style(c.ink),
                            cursorColor: c.ink,
                            decoration: const InputDecoration(
                              isCollapsed: true,
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(
                                vertical: _pad,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (suffix != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: _pad),
                  child: Text(suffix, style: style(c.inkSoft)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ValueField extends StatefulWidget {
  const _ValueField({
    super.key,
    required this.mugId,
    required this.stored,
    required this.storedCurrency,
    required this.displayCurrency,
    required this.guideEur,
    required this.rates,
  });

  final String mugId;

  /// The stored value, read once when the field appears.
  final num? stored;

  /// The currency code of [stored].
  final String storedCurrency;

  /// The currency chosen in Settings, used when nothing is stored. A value in
  /// another currency shows its conversion into it.
  final DisplayCurrency displayCurrency;

  /// The middle of the catalog range in EUR, or null.
  final num? guideEur;

  /// The rates to convert with: the catalog's, else the built-in ones.
  final EurRates rates;

  @override
  State<_ValueField> createState() => _ValueFieldState();
}

class _ValueFieldState extends State<_ValueField> {
  /// The currency of this field, fixed while it is on screen, so clearing the
  /// text and typing again does not change the currency under the user.
  late final String _currency = widget.stored == null
      ? widget.displayCurrency.code
      : widget.storedCurrency;

  /// The number now in the field, for the conversion line.
  late num? _amount = widget.stored;

  late final TextEditingController _controller = TextEditingController(
    text: widget.stored == null ? '' : _plain(widget.stored!),
  );

  static final _allowed = FilteringTextInputFormatter.allow(
    RegExp(r'^\d*[.,]?\d*$'),
  );

  /// 25 for 25.0, else the number as it is.
  static String _plain(num v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _changed(String raw) {
    final store = CollectionScope.storeOf(context);
    final text = raw.trim().replaceAll(',', '.');
    if (text.isEmpty) {
      setState(() => _amount = null);
      store.setValue(widget.mugId, null);
      return;
    }
    final typed = double.tryParse(text);
    if (typed == null || !typed.isFinite) return;
    setState(() => _amount = typed);
    store.setValue(widget.mugId, typed, currency: _currency);
  }

  @override
  Widget build(BuildContext context) {
    final guide = widget.guideEur;
    final amount = _amount;
    final rate = eurRateOf(_currency, widget.rates);
    final placeholder = guide == null || rate == null
        ? null
        : (guide * rate).round();
    final field = _SlipField(
      fieldKey: const ValueKey('value-input'),
      label: Strings.detailValue,
      help: Strings.valueHint(_currency),
      controller: _controller,
      onChanged: _changed,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [_allowed],
      textAlign: TextAlign.end,
      hint: placeholder == null ? null : '$placeholder',
      suffix: _currency,
      index: 4,
    );
    return _FactRow(
      label: Strings.detailValue,
      hint: Strings.valueHint(_currency),
      extra: amount == null
          ? null
          : valueWithConversion(
              amount,
              _currency,
              widget.displayCurrency,
              widget.rates,
            ),
      spoken: false,
      trailing: _stack(context) ? field : SizedBox(width: 152, child: field),
    );
  }
}

/// The user's free-text note on a mug, owned or on the wishlist.
class _NoteField extends StatefulWidget {
  const _NoteField({super.key, required this.mugId, required this.stored});

  final String mugId;

  /// The stored note, read once when the field appears.
  final String? stored;

  @override
  State<_NoteField> createState() => _NoteFieldState();
}

class _NoteFieldState extends State<_NoteField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.stored ?? '',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        ExcludeSemantics(
          child: Text(Strings.detailNote, style: text.labelLarge),
        ),
        _SlipField(
          fieldKey: const ValueKey('note-input'),
          label: Strings.detailNote,
          controller: _controller,
          onChanged: (t) =>
              CollectionScope.storeOf(context).setNote(widget.mugId, t),
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          minLines: 3,
          maxLines: 8,
          inputFormatters: [
            LengthLimitingTextInputFormatter(CollectionEntry.maxNoteLength),
          ],
          hint: Strings.noteHint,
          index: 5,
        ),
      ],
    );
  }
}

/// The extra copies of an owned mug, with minus and plus.
class _CopiesStepper extends StatelessWidget {
  const _CopiesStepper({super.key, required this.mugId, required this.count});

  final String mugId;
  final int count;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final store = CollectionScope.storeOf(context);
    final stepper = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.xs,
      children: [
        PencilStickerButton(
          key: const ValueKey('copies-fewer'),
          glyph: PencilGlyph.minus,
          label: Strings.fewerCopies,
          index: 0,
          onPressed: count > 0
              ? () => store.setDuplicates(mugId, count - 1)
              : null,
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 32),
          child: Text(
            Strings.number(count),
            textAlign: TextAlign.center,
            style: text.titleMedium,
          ),
        ),
        PencilStickerButton(
          key: const ValueKey('copies-more'),
          glyph: PencilGlyph.plus,
          label: Strings.moreCopies,
          index: 1,
          onPressed: count < CollectionEntry.maxDuplicates
              ? () => store.setDuplicates(mugId, count + 1)
              : null,
        ),
      ],
    );
    final row = _FactRow(
      label: Strings.detailCopies,
      hint: Strings.copiesHint,
      trailing: _stack(context)
          ? Align(alignment: AlignmentDirectional.centerEnd, child: stepper)
          : stepper,
    );
    // From three extra copies a small tower of paper mugs stands under it.
    if (count < CopiesTower.minCopies) return row;
    return Column(
      children: [
        row,
        CopiesTower(copies: count),
      ],
    );
  }
}
