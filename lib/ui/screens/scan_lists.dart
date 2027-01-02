// The lists of the camera page, "Which mug is this?" and the search, and the
// small pieces they share with the rest of the page.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../logic/mug_search.dart';
import '../../models/app_settings.dart';
import '../../models/catalog.dart';
import '../../models/mug.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../catalog_scope.dart';
import '../collection_scope.dart';
import '../pencil/pencil.dart';
import '../ui_scale.dart';
import '../widgets/camera_parts.dart';
import '../widgets/catalog_mug_image.dart';
import '../widgets/suggested_price.dart';
import '../widgets/whole_name.dart';
import '../widgets/yes_tick.dart';
import 'missing/missing_filters.dart';

/// True when text is large: rows give way to columns.
bool isLargeText(BuildContext context) =>
    UiScale.textFactorOf(context) >= UiScale.roomyTextFactor;

/// "You have it" under a likely mug: the tick and the words.
class OwnedMark extends StatelessWidget {
  const OwnedMark({super.key, required this.style, this.centred = false});

  final TextStyle? style;

  /// Under a picture, the tick stands over the words to leave them the width.
  final bool centred;

  @override
  Widget build(BuildContext context) {
    const tick = YesTick(size: 16);
    final words = Text(
      Strings.youHaveIt,
      textAlign: centred ? TextAlign.center : TextAlign.start,
      style: style,
    );
    return centred
        ? Column(mainAxisSize: MainAxisSize.min, children: [tick, words])
        : Row(
            spacing: AppSpacing.xs,
            children: [
              tick,
              Flexible(child: words),
            ],
          );
  }
}

/// The list of likely mugs: a dimmed screen with a card at the bottom, one
/// row per mug (the catalog cut-out, the name, the year) and "None of these".
/// With "Add with my own photo" ticked, a tap on a mug keeps the user's
/// picture instead of the catalog's.
class ScanChoiceSheet extends StatefulWidget {
  const ScanChoiceSheet({
    super.key,
    required this.mugs,
    required this.onPick,
    required this.onNone,
    this.offerOwn = true,
  });

  /// Whether "Add with my own photo" is there to tick.
  final bool offerOwn;

  final List<Mug> mugs;
  final void Function(Mug mug, {required bool own}) onPick;
  final VoidCallback onNone;

  @override
  State<ScanChoiceSheet> createState() => _ChoiceSheetState();
}

class _ChoiceSheetState extends State<ScanChoiceSheet> {
  static const double _picture = 64;

  bool _own = false;

  @override
  Widget build(BuildContext context) {
    final mugs = widget.mugs;
    final collection = CollectionScope.of(context);
    final text = Theme.of(context).textTheme;
    final height = MediaQuery.sizeOf(context).height;
    final large = isLargeText(context);
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: height * 0.8),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s),
          child: PencilCard(
            key: const ValueKey('scan-sheet'),
            carriesText: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.s,
              children: [
                Flexible(
                  child: ScrollsIfTall(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: AppSpacing.s,
                      children: [
                        // Live: a screen reader says that the list is up.
                        Semantics(
                          header: true,
                          liveRegion: true,
                          child: Text(
                            Strings.scanWhich,
                            textAlign: TextAlign.center,
                            style: text.titleMedium,
                          ),
                        ),
                        if (widget.offerOwn)
                          MergeSemantics(
                            child: Semantics(
                              toggled: _own,
                              child: PencilPressable(
                                key: const ValueKey('scan-own'),
                                onTap: () => setState(() => _own = !_own),
                                semanticLabel: Strings.scanOwnPhoto,
                                builder: (context, press, lift, focused) =>
                                    PencilLiftChild(
                                      press: press,
                                      lift: lift,
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          minHeight: AppSizes.tap + 0.5,
                                        ),
                                        child: Row(
                                          spacing: AppSpacing.sm,
                                          children: [
                                            PencilRadioMark(selected: _own),
                                            Expanded(
                                              child: ExcludeSemantics(
                                                child: Text(
                                                  Strings.scanOwnPhoto,
                                                  style: text.bodyLarge,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                              ),
                            ),
                          ),
                        for (var i = 0; i < mugs.length; i++)
                          PencilCard(
                            key: ValueKey('scan-choice-${mugs[i].id}'),
                            index: i,
                            onTap: () => widget.onPick(mugs[i], own: _own),
                            semanticLabel: [
                              mugs[i].localName,
                              if (collection.isOwned(mugs[i].id))
                                Strings.youHaveIt,
                            ].join(', '),
                            padding: const EdgeInsets.all(AppSpacing.s),
                            child: Row(
                              spacing: large ? AppSpacing.s : AppSpacing.m,
                              children: [
                                CatalogMugImage(mug: mugs[i], size: _picture),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      ExcludeSemantics(
                                        child: WholeName(
                                          mugs[i].localName,
                                          joints: mugs[i].nameJoints,
                                          maxLines: large ? null : 2,
                                          style: text.bodyLarge,
                                        ),
                                      ),
                                      if (Strings.mugMeta(
                                            mugs[i].year,
                                            mugs[i].localSeries,
                                          )
                                          case final String meta)
                                        Text(meta, style: text.bodySmall),
                                      SuggestedPrice(
                                        key: ValueKey(
                                          'scan-price-${mugs[i].id}',
                                        ),
                                        mug: mugs[i],
                                        style: text.bodySmall,
                                      ),
                                      if (collection.isOwned(mugs[i].id))
                                        ExcludeSemantics(
                                          child: OwnedMark(
                                            style: text.bodySmall,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                PencilButton(
                  key: const ValueKey('scan-none'),
                  index: 1,
                  primary: false,
                  onPressed: widget.onNone,
                  label: Strings.scanNone,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The search of the whole catalog, from the strip: a dimmed screen with a
/// card at the bottom, the search field, the matching mugs (built lazily) and
/// "Back". It finds what "Find a mug" finds.
class ScanSearchSheet extends StatefulWidget {
  const ScanSearchSheet({
    super.key,
    required this.onPick,
    required this.onClose,
  });

  final ValueChanged<Mug> onPick;
  final VoidCallback onClose;

  @override
  State<ScanSearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends State<ScanSearchSheet> {
  String _query = '';

  /// Keeps the field, with its focus, when the sheet changes shape as the
  /// keyboard opens.
  final GlobalKey _field = GlobalKey();

  static const double _picture = 48;
  static const double _roomForTitle = 200;

  // Sorted once per catalog and language; searched again only when the query
  // or the sorted list changes.
  (Catalog?, String)? _sortedFor;
  List<Mug> _sorted = const [];
  String? _searched;
  List<Mug> _shown = const [];
  bool _close = false;

  void _search(Catalog? catalog) {
    final next = (catalog, L10n.language);
    if (next != _sortedFor) {
      _sortedFor = next;
      _sorted = sortedMugs(catalog?.mugs ?? const <Mug>[], SortOrder.name);
      _searched = null;
    }
    final query = _query.trim();
    if (query == _searched) return;
    _searched = query;
    _shown = catalog == null ? _sorted : searchMugs(catalog, _sorted, query);
    _close = false;
    if (catalog != null && _shown.isEmpty) {
      _shown = closestMugs(catalog, query);
      _close = _shown.isNotEmpty;
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final height = MediaQuery.sizeOf(context).height;
    final large = isLargeText(context);
    _search(CatalogScope.of(context).catalog);
    final shown = _shown;
    // The line over the near matches is the first item of the list.
    final head = _close ? 1 : 0;
    final title = Semantics(
      header: true,
      child: Text(
        Strings.scanSearchTitle,
        textAlign: TextAlign.center,
        style: text.titleMedium,
      ),
    );
    final field = KeyedSubtree(
      key: _field,
      child: PencilTextField(
        key: const ValueKey('scan-search-field'),
        hint: Strings.findHint,
        textInputAction: TextInputAction.search,
        onChanged: (q) => setState(() => _query = q),
      ),
    );
    final empty = Center(
      child: Semantics(
        liveRegion: true,
        child: Text(
          Strings.scanSearchEmpty,
          textAlign: TextAlign.center,
          style: text.bodyMedium,
        ),
      ),
    );
    Widget row(BuildContext context, int i) {
      if (i < head) {
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
          child: Semantics(
            liveRegion: true,
            child: Text(Strings.closeNames, style: text.bodyMedium),
          ),
        );
      }
      final mug = shown[i - head];
      final meta = Strings.mugMeta(mug.year, mug.localSeries);
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
        child: PencilCard(
          key: ValueKey('scan-search-${mug.id}'),
          onTap: () => widget.onPick(mug),
          semanticLabel: [mug.localName, ?meta].join(', '),
          padding: const EdgeInsets.all(AppSpacing.xs),
          child: ExcludeSemantics(
            child: Row(
              spacing: AppSpacing.s,
              children: [
                CatalogMugImage(mug: mug, size: _picture),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      WholeName(
                        mug.localName,
                        joints: mug.nameJoints,
                        maxLines: large ? null : 2,
                        style: text.bodyLarge,
                      ),
                      if (meta != null) Text(meta, style: text.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s),
        child: PencilCard(
          key: const ValueKey('scan-search-sheet'),
          carriesText: false,
          child: SizedBox(
            height: height * 0.7,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.s,
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      // Large text or the keyboard up: the title and the field
                      // scroll with the list, so all of it can be reached.
                      if (large || box.maxHeight < 260) {
                        return CustomScrollView(
                          slivers: [
                            SliverList.list(
                              children: [
                                // With the keyboard up there is no room for
                                // the title and a result; the field's own
                                // words say what it is for.
                                if (box.maxHeight >= _roomForTitle) ...[
                                  title,
                                  const SizedBox(height: AppSpacing.s),
                                ],
                                field,
                                const SizedBox(height: AppSpacing.s),
                                if (shown.isEmpty) empty,
                              ],
                            ),
                            SliverList.builder(
                              itemCount: head + shown.length,
                              itemBuilder: row,
                            ),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: AppSpacing.s,
                        children: [
                          title,
                          field,
                          Expanded(
                            child: shown.isEmpty
                                ? empty
                                : ListView.builder(
                                    itemCount: head + shown.length,
                                    itemBuilder: row,
                                  ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                PencilButton(
                  key: const ValueKey('scan-search-back'),
                  primary: false,
                  onPressed: widget.onClose,
                  label: Strings.back,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
