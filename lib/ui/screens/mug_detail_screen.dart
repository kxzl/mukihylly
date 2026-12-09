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
import '../widgets/catalog_pending.dart';
import '../widgets/mug_picture.dart';
import '../widgets/sub_page.dart';
import '../widgets/toggle_mark.dart';
import 'my_photo_screen.dart';
import 'overview/overview_stats.dart';

/// The detail screen of one mug, found in the catalog by [mugId].
class MugDetailScreen extends StatelessWidget {
  const MugDetailScreen({super.key, required this.mugId});

  final String mugId;

  @override
  Widget build(BuildContext context) {
    final state = CatalogScope.of(context);
    final catalog = state.catalog;
    final Widget body;
    if (catalog == null) {
      body = CatalogPending(state: state);
    } else {
      final mug = catalog.mugs.where((m) => m.id == mugId).firstOrNull;
      body = mug == null
          ? Center(child: Text(Strings.mugNotFound))
          : _MugBody(mug: mug);
    }
    return SubPage(title: Strings.detailTitle, body: body);
  }
}

class _MugBody extends StatelessWidget {
  const _MugBody({required this.mug});

  final Mug mug;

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
    return PopUpScope(
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.m),
        children: [
          // The picture does not pop up: the mug card flies into this place
          // from the shelf (MugFlightRoute), then the rest pops up.
          Center(
            child: MarkHop(
              active: entry?.mark == Mark.owned,
              child: MugHero(
                mugId: mug.id,
                spot: MugHeroSpot.page,
                // The user's own photo when there is one, else the catalog
                // picture, else the placeholder.
                child: MugPicture(mug: mug, size: 160),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          PopUp(
            child: Text(
              mug.name,
              style: text.headlineMedium,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          PopUp(
            child: _Panel(
              child: Column(
                children: [
                  if (year != null) _Fact(Strings.detailYear, '$year'),
                  if (series != null) _Fact(Strings.detailSeries, series),
                  _Fact(Strings.detailEdition, Strings.edition(mug.edition)),
                  _Fact(
                    Strings.detailStatus,
                    retired == null
                        ? Strings.inShops
                        : Strings.retiredIn(retired),
                  ),
                  if (guide != null) _Fact(Strings.detailGuide, guide),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          PopUp(
            child: _Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.m,
                children: [
                  _MarkButtons(mugId: mug.id, mark: entry?.mark),
                  if (entry != null &&
                      entry.mark == Mark.owned &&
                      CaptureScope.of(context) != null)
                    _PhotoButtons(mugId: mug.id, hasPhoto: entry.photo != null),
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
          if (guide != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.m),
              child: Text(Strings.guideNote, style: text.bodySmall),
            ),
        ],
      ),
    );
  }
}

/// A card of the detail screen.
class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return DecoratedBox(
      decoration: context.appSticker.decoration(colors.card),
      child: Padding(padding: const EdgeInsets.all(AppSpacing.m), child: child),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          Expanded(child: Text(label, style: text.bodySmall)),
          Text(value, style: text.bodyLarge),
        ],
      ),
    );
  }
}

/// Owned and Wishlist: a tap sets the mark, a tap on the chosen one removes it.
class _MarkButtons extends StatelessWidget {
  const _MarkButtons({required this.mugId, required this.mark});

  final String mugId;
  final Mark? mark;

  @override
  Widget build(BuildContext context) {
    final owned = mark == Mark.owned;
    final wished = mark == Mark.wishlist;
    return Semantics(
      container: true,
      label: Strings.detailMark,
      child: Row(
        spacing: AppSpacing.s,
        children: [
          Expanded(
            child: _MarkButton(
              key: const ValueKey('mark-owned'),
              selected: owned,
              onPressed: () => toggleMark(context, mugId, Mark.owned),
              child: Text(Strings.markOwned),
            ),
          ),
          Expanded(
            child: _MarkButton(
              key: const ValueKey('mark-wishlist'),
              selected: wished,
              onPressed: () => toggleMark(context, mugId, Mark.wishlist),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: AppSpacing.xs,
                children: [
                  MarkHop(
                    active: wished,
                    tag: const PencilIcon(PencilGlyph.wishlistFilled, size: 20),
                    child: const PencilIcon(
                      PencilGlyph.wishlistOutline,
                      size: 20,
                    ),
                  ),
                  Flexible(
                    child: Text(
                      Strings.markWishlist,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MarkButton extends StatelessWidget {
  const _MarkButton({
    super.key,
    required this.selected,
    required this.onPressed,
    required this.child,
  });

  final bool selected;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: selected
          ? FilledButton(onPressed: onPressed, child: child)
          : OutlinedButton(onPressed: onPressed, child: child),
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(Strings.photoRemoveTitle),
        content: Text(Strings.photoRemoveBody),
        actions: [
          TextButton(
            key: const ValueKey('photo-remove-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(Strings.photoCancel),
          ),
          TextButton(
            key: const ValueKey('photo-remove-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(Strings.photoRemoveConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    store.clearPhoto(mugId);
    await photos?.delete(mugId);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s,
      children: [
        OutlinedButton(
          key: const ValueKey('photo-add'),
          onPressed: () => MyPhotoScreen.open(context, mugId),
          child: Text(hasPhoto ? Strings.photoReplace : Strings.photoAdd),
        ),
        if (hasPhoto)
          TextButton(
            key: const ValueKey('photo-remove'),
            onPressed: () => _remove(context),
            child: Text(Strings.photoRemove),
          ),
      ],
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
    final text = Theme.of(context).textTheme;
    final guide = widget.guideEur;
    final rate = eurRateOf(_currency);
    final placeholder = guide == null || rate == null
        ? null
        : (guide * rate).round();
    return Row(
      spacing: AppSpacing.m,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(Strings.detailValue, style: text.labelLarge),
              Text(Strings.valueHint(_currency), style: text.bodySmall),
            ],
          ),
        ),
        SizedBox(
          width: 112,
          child: TextField(
            key: const ValueKey('value-input'),
            controller: _controller,
            onChanged: _changed,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_allowed],
            textAlign: TextAlign.end,
            decoration: InputDecoration(
              isDense: true,
              hintText: placeholder == null ? null : '$placeholder',
              suffixText: _currency,
            ),
          ),
        ),
      ],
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
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xs,
      children: [
        Text(Strings.detailNote, style: text.labelLarge),
        TextField(
          key: const ValueKey('note-input'),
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
          decoration: InputDecoration(
            isDense: true,
            hintText: Strings.noteHint,
          ),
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
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(Strings.detailCopies, style: text.labelLarge),
              Text(Strings.copiesHint, style: text.bodySmall),
            ],
          ),
        ),
        IconButton(
          key: const ValueKey('copies-fewer'),
          tooltip: Strings.fewerCopies,
          onPressed: count > 0
              ? () => store.setDuplicates(mugId, count - 1)
              : null,
          icon: _Stepper(PencilGlyph.minus, enabled: count > 0),
        ),
        SizedBox(
          width: 32,
          child: Text(
            Strings.number(count),
            textAlign: TextAlign.center,
            style: text.titleMedium,
          ),
        ),
        IconButton(
          key: const ValueKey('copies-more'),
          tooltip: Strings.moreCopies,
          onPressed: count < CollectionEntry.maxDuplicates
              ? () => store.setDuplicates(mugId, count + 1)
              : null,
          icon: _Stepper(
            PencilGlyph.plus,
            enabled: count < CollectionEntry.maxDuplicates,
          ),
        ),
      ],
    );
  }
}

/// The plus or minus of the copies row. Drawn in the disabled ink while the
/// button is off, as a Material icon button would draw it.
class _Stepper extends StatelessWidget {
  const _Stepper(this.glyph, {required this.enabled});

  final PencilGlyph glyph;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return PencilIcon(glyph, disabled: !enabled);
  }
}
