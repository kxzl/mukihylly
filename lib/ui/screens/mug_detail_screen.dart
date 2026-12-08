// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/collection_entry.dart';
import '../../models/mug.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../catalog_scope.dart';
import '../collection_scope.dart';
import '../motion/motion.dart';
import '../widgets/catalog_pending.dart';
import '../widgets/mug_image.dart';
import '../widgets/sub_page.dart';
import '../widgets/toggle_mark.dart';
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
          ? const Center(child: Text(Strings.mugNotFound))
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
    final guideShown =
        hint != null && hint.currency == catalogCurrency;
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
          PopUp(
            child: Center(
              child: MarkHop(
                active: entry?.mark == Mark.owned,
                // TODO(design): the mug picture comes with the image pack.
                child: const MugImage(image: null, size: 160),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          PopUp(
            child: Text(
              mug.name,
              style: text.headlineSmall,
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
                  if (entry != null && entry.mark == Mark.owned) ...[
                    _ValueField(
                      key: ValueKey('value-${mug.id}'),
                      mugId: mug.id,
                      stored: entry.value,
                      rate: rate,
                      currencyCode: currency.code,
                      placeholder: mid == null ? null : (mid * rate).round(),
                    ),
                    _CopiesStepper(
                      key: ValueKey('copies-${mug.id}'),
                      mugId: mug.id,
                      count: entry.duplicates,
                    ),
                  ],
                  if (entry != null)
                    _Fact(Strings.detailAdded, Strings.date(entry.added)),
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
              child: const Text(Strings.markOwned),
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
                    child: Icon(
                      wished ? Icons.favorite : Icons.favorite_border,
                      size: 18,
                    ),
                  ),
                  const Flexible(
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

/// The value of one copy, typed in the display currency and stored in EUR.
/// Empty means "use the rough guide".
// TODO(design): mugs with no value could nudge the user to type one (README
// "Not decided" 10).
class _ValueField extends StatefulWidget {
  const _ValueField({
    super.key,
    required this.mugId,
    required this.stored,
    required this.rate,
    required this.currencyCode,
    required this.placeholder,
  });

  final String mugId;

  /// The stored value in EUR, read once when the field appears.
  final num? stored;
  final double rate;
  final String currencyCode;

  /// The rough guide in the display currency, shown while the field is empty.
  final int? placeholder;

  @override
  State<_ValueField> createState() => _ValueFieldState();
}

class _ValueFieldState extends State<_ValueField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.stored == null
        ? ''
        : '${(widget.stored! * widget.rate).round()}',
  );

  static final _allowed = FilteringTextInputFormatter.allow(
    RegExp(r'^\d*[.,]?\d*$'),
  );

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
    store.setValue(widget.mugId, typed / widget.rate);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final placeholder = widget.placeholder;
    return Row(
      spacing: AppSpacing.m,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(Strings.detailValue, style: text.labelLarge),
              Text(
                Strings.valueHint(widget.currencyCode),
                style: text.bodySmall,
              ),
            ],
          ),
        ),
        SizedBox(
          width: 112,
          child: TextField(
            controller: _controller,
            onChanged: _changed,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_allowed],
            textAlign: TextAlign.end,
            decoration: InputDecoration(
              isDense: true,
              hintText: placeholder == null ? null : '$placeholder',
              suffixText: widget.currencyCode,
            ),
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
          icon: const Icon(Icons.remove),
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
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}
