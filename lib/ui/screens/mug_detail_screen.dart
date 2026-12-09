// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/collection_entry.dart';
import '../../models/mug.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../catalog_scope.dart';
import '../capture_scope.dart';
import '../collection_scope.dart';
import '../motion/motion.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../widgets/catalog_pending.dart';
import '../widgets/mug_picture.dart';
import '../widgets/sub_page.dart';
import '../widgets/toggle_mark.dart';
import 'my_photo_screen.dart';
import 'overview/overview_stats.dart';

/// The detail screen of one mug, found in the catalog by [mugId].
class MugDetailScreen extends StatelessWidget {
  const MugDetailScreen({super.key, required this.mugId, this.placeholderSlot});

  final String mugId;

  /// The placeholder colour slot the mug had in the list it was opened from,
  /// or null for its own series slot (a deep link).
  final int? placeholderSlot;

  @override
  Widget build(BuildContext context) {
    final state = CatalogScope.of(context);
    final catalog = state.catalog;
    final Widget body;
    // The sign carries the mug's name once the mug is found; the generic
    // "Mug" stays for the loading, error and not-found pages.
    String title = Strings.detailTitle;
    if (catalog == null) {
      body = CatalogPending(state: state);
    } else {
      final mug = catalog.mugs.where((m) => m.id == mugId).firstOrNull;
      if (mug == null) {
        body = Center(child: Text(Strings.mugNotFound));
      } else {
        title = mug.name;
        body = _MugBody(mug: mug, placeholderSlot: placeholderSlot);
      }
    }
    // The pop-up spread: the full scene, no wash (art pass, finding 1).
    return SubPage(title: title, backdrop: SubPageBackdrop.scene, body: body);
  }
}

class _MugBody extends StatelessWidget {
  const _MugBody({required this.mug, this.placeholderSlot});

  final Mug mug;
  final int? placeholderSlot;

  /// The middle of the catalog range in EUR, or null. A range in another
  /// currency is ignored.
  num? _guideMid() {
    final hint = mug.valueHint;
    if (hint == null || hint.currency != catalogCurrency) return null;
    return (hint.low + hint.high) / 2;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final collection = CollectionScope.of(context);
    final entry = collection.entryOf(mug.id);
    final currency = collection.settings.currency;
    final rate = eurRates[currency] ?? 1;
    final year = mug.year;
    final series = mug.series;
    final retired = mug.retired;
    final hint = mug.valueHint;
    final guideShown = hint != null && hint.currency == catalogCurrency;
    String money(num eur) => Strings.money(eur * rate, currency);
    final guide = !guideShown
        ? null
        : hint.low == hint.high
        ? money(hint.low)
        : Strings.guideRange(money(hint.low), money(hint.high));
    final mid = _guideMid();
    final c = context.pencil.colors;
    return PopUpScope(
      child: ListView(
        // Air round the cards, so the scene shows: above the mug card,
        // between it and the buttons, and under the last card when the page
        // is scrolled to its end. Only the gaps grow; no tap target shrinks.
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.m,
          AppSpacing.l,
          AppSpacing.m,
          AppSpacing.xl,
        ),
        children: [
          // The mug card is the hero of the page. The picture does not pop
          // up: the mug card flies into this place from the shelf
          // (MugFlightRoute), then the rest pops up. The card under it is
          // straight (no tilt), so the flight lands on the same rectangle the
          // picture has.
          Center(
            child: PencilCard(
              carriesText: false,
              padding: const EdgeInsets.all(AppSpacing.l),
              child: MarkHop(
                active: entry?.mark == Mark.owned,
                child: MugHero(
                  mugId: mug.id,
                  spot: MugHeroSpot.page,
                  // The user's own photo when there is one, else the catalog
                  // picture, else the same cut-paper mug the shelf draws, so
                  // the flight lands on the picture it lifted.
                  child: MugPicture(
                    mug: mug,
                    size: _pictureSize,
                    pencilPlaceholder: true,
                    placeholderSlot: placeholderSlot,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.l),
          PopUp(
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: AppSpacing.m,
              runSpacing: AppSpacing.s,
              children: [
                // Labels of this page, not hung from anything: no string, no
                // hole (the hanging kind ended in thin air under the card).
                PencilTag(
                  label: Strings.edition(mug.edition),
                  index: 0,
                  hanging: false,
                ),
                PencilTag(
                  label: retired == null
                      ? Strings.inShops
                      : Strings.retiredIn(retired),
                  index: 1,
                  hanging: false,
                  // A retired mug is the one state worth a colour.
                  accent: retired == null ? null : c.lamp,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          PopUp(
            child: Column(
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
          ),
          if (year != null || series != null || guide != null || entry != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.m),
              child: PopUp(
                // One card for every fact: what the catalog says, then what
                // the owner keeps. Each row is a label and its value.
                child: PencilCard(
                  index: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.m,
                    children: [
                      if (year != null) _Fact(Strings.detailYear, '$year'),
                      if (series != null) _Fact(Strings.detailSeries, series),
                      if (guide != null) _Fact(Strings.detailGuide, guide),
                      if (entry != null && entry.mark == Mark.owned) ...[
                        _ValueField(
                          key: ValueKey('value-${mug.id}'),
                          mugId: mug.id,
                          stored: entry.value,
                          storedCurrency: entry.currency,
                          displayCurrency: currency.code,
                          guideEur: mid,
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
                        _Fact(Strings.detailAdded, Strings.date(entry.added)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          if (guide != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.m),
              child: Text(Strings.guideNote, style: text.bodySmall),
            ),
        ],
      ),
    );
  }

  /// Side of the mug picture, and of the Hero the card flies into.
  static const double _pictureSize = 200;
}

/// True when the text is large enough that a row of two buttons or a label
/// beside a field no longer fits: the pieces stack instead.
bool _stack(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(AppTextSizes.button) >
    AppTextSizes.button * 1.3;

/// One row of the facts card: a label (with an optional hint under it) on the
/// left and its value or control on the right. A large text size stacks the
/// two, so nothing is squeezed. Every row of the card is built from this, so
/// the labels and values line up the same way.
class _FactRow extends StatelessWidget {
  const _FactRow({required this.label, this.hint, required this.trailing});

  final String label;
  final String? hint;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final hint = this.hint;
    final labels = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: text.labelLarge),
        if (hint != null) Text(hint, style: text.bodySmall),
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

/// Owned and Wishlist: a tap sets the mark, a tap on the chosen one removes it.
/// The chosen one is the washed (primary) button, the other is paper only.
class _MarkButtons extends StatelessWidget {
  const _MarkButtons({required this.mugId, required this.mark});

  final String mugId;
  final Mark? mark;

  @override
  Widget build(BuildContext context) {
    final owned = mark == Mark.owned;
    final wished = mark == Mark.wishlist;
    final buttons = [
      _MarkButton(
        key: const ValueKey('mark-owned'),
        selected: owned,
        index: 0,
        label: Strings.markOwned,
        onPressed: () => toggleMark(context, mugId, Mark.owned),
      ),
      // The stars play once when a tap fills the heart (decision N).
      PencilStarBurst(
        filled: wished,
        child: _MarkButton(
          key: const ValueKey('mark-wishlist'),
          selected: wished,
          index: 1,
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
        2 * (PencilTokens.buttonBand + PencilTokens.calmSide + AppSpacing.m);
  }
}

class _MarkButton extends StatelessWidget {
  const _MarkButton({
    super.key,
    required this.selected,
    required this.index,
    required this.label,
    required this.onPressed,
    this.glyph,
  });

  final bool selected;
  final int index;
  final String label;
  final VoidCallback onPressed;

  /// A pencil icon before the label, or null.
  final PencilGlyph? glyph;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: PencilButton(
        label: label,
        index: index,
        primary: selected,
        glyph: glyph,
        onPressed: onPressed,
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
    await photos?.delete(mugId);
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

/// A text field on a cut-out paper strip: a real [TextField] with no border of
/// its own, the hint as plain text behind it while it is empty (Material's
/// hint fades through an opacity layer). The kit's own field is one line with
/// no keyboard type, so the value and the note are built here from the same
/// pieces. [fieldKey] goes on the [TextField].
class _PaperField extends StatefulWidget {
  const _PaperField({
    required this.fieldKey,
    required this.controller,
    required this.onChanged,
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
  State<_PaperField> createState() => _PaperFieldState();
}

class _PaperFieldState extends State<_PaperField> {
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
    return PencilCard(
      index: widget.index,
      carriesText: false,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.sm,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.tap - 2 * 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.s,
          children: [
            Expanded(
              child: MergeSemantics(
                child: Stack(
                  alignment: end
                      ? AlignmentDirectional.topEnd
                      : AlignmentDirectional.topStart,
                  children: [
                    if (hint != null)
                      ListenableBuilder(
                        listenable: widget.controller,
                        builder: (context, _) => widget.controller.text.isEmpty
                            ? Text(
                                hint,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: style(c.inkSoft),
                              )
                            : const SizedBox.shrink(),
                      ),
                    TextField(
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
                        contentPadding: EdgeInsets.symmetric(vertical: 2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (suffix != null) Text(suffix, style: style(c.inkSoft)),
          ],
        ),
      ),
    );
  }
}

/// The value of one copy, in the currency it was typed in. A value that is
/// already stored shows in its own currency; an empty field takes the display
/// currency. Empty means "use the rough guide".
// Owner decision 2026-12-08, Q10: no nudge to type a value. Keep it quiet.
class _ValueField extends StatefulWidget {
  const _ValueField({
    super.key,
    required this.mugId,
    required this.stored,
    required this.storedCurrency,
    required this.displayCurrency,
    required this.guideEur,
  });

  final String mugId;

  /// The stored value, read once when the field appears.
  final num? stored;

  /// The currency code of [stored].
  final String storedCurrency;

  /// The currency code chosen in Settings, used when nothing is stored.
  final String displayCurrency;

  /// The middle of the catalog range in EUR, or null.
  final num? guideEur;

  @override
  State<_ValueField> createState() => _ValueFieldState();
}

class _ValueFieldState extends State<_ValueField> {
  /// The currency of this field, fixed while it is on screen, so clearing the
  /// text and typing again does not change the currency under the user.
  late final String _currency = widget.stored == null
      ? widget.displayCurrency
      : widget.storedCurrency;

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
      store.setValue(widget.mugId, null);
      return;
    }
    final typed = double.tryParse(text);
    if (typed == null || !typed.isFinite) return;
    store.setValue(widget.mugId, typed, currency: _currency);
  }

  @override
  Widget build(BuildContext context) {
    final guide = widget.guideEur;
    final rate = eurRateOf(_currency);
    final placeholder = guide == null || rate == null
        ? null
        : (guide * rate).round();
    final field = _PaperField(
      fieldKey: const ValueKey('value-input'),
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
      trailing: _stack(context) ? field : SizedBox(width: 136, child: field),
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
        Text(Strings.detailNote, style: text.labelLarge),
        _PaperField(
          fieldKey: const ValueKey('note-input'),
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
    return _FactRow(
      label: Strings.detailCopies,
      hint: Strings.copiesHint,
      trailing: _stack(context)
          ? Align(alignment: AlignmentDirectional.centerEnd, child: stepper)
          : stepper,
    );
  }
}
