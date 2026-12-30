// The widgets of the scan screen. They hold no state of the live loop.
part of 'scan_screen.dart';

/// True when text is large: rows give way to columns.
bool _isLarge(BuildContext context) =>
    UiScale.textFactorOf(context) >= UiScale.roomyTextFactor;

/// True when text is so large, or large on so narrow a screen, that the
/// likely mugs need the height: less air, and what can wait
/// goes under the fold.
bool _isCompact(BuildContext context) =>
    UiScale.textFactorOf(context) >= _compactFrom ||
    _isLarge(context) && _isNarrow(context);

/// Just under Large with the phone's own font at 1.3.
const double _compactFrom = 1.45;

/// A 320 dp phone at Extra large, in layout units.
bool _isNarrow(BuildContext context) => MediaQuery.sizeOf(context).width < 260;

/// The line height of headings and names where [_isCompact].
const double _tightLines = 1.15;

TextStyle? _tight(BuildContext context, TextStyle? style) =>
    _isCompact(context) ? style?.copyWith(height: _tightLines) : style;

enum _Slot { view, readout, controls, scrim, choices, search, bar, undo }

/// The widest the controls and the lists get: on a tablet they
/// stand in the middle, under the mug, not across the whole screen.
const double _sheetWidth = 520;

/// The top bar at the top, the view and the scrim over the whole screen, and
/// everything else in what is left under the bar, so nothing lies under Close
/// or Done however tall the bar grows.
class _UnderBar extends MultiChildLayoutDelegate {
  @override
  void performLayout(Size size) {
    final bar = layoutChild(
      _Slot.bar,
      BoxConstraints(
        minWidth: size.width,
        maxWidth: size.width,
        maxHeight: size.height,
      ),
    );
    positionChild(_Slot.bar, Offset.zero);
    for (final slot in _Slot.values) {
      if (slot == _Slot.bar || !hasChild(slot)) continue;
      final full = slot == _Slot.view || slot == _Slot.scrim;
      final top = full ? 0.0 : bar.height;
      final width = full ? size.width : math.min(size.width, _sheetWidth);
      layoutChild(slot, BoxConstraints.tight(Size(width, size.height - top)));
      positionChild(slot, Offset((size.width - width) / 2, top));
    }
  }

  @override
  bool shouldRelayout(_UnderBar old) => false;
}

/// The dimmed screen behind a list or the search.
class _Scrim extends StatelessWidget {
  const _Scrim({this.onTap, this.scrimKey});

  final VoidCallback? onTap;
  final Key? scrimKey;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return GestureDetector(
      key: scrimKey,
      behavior: HitTestBehavior.opaque,
      // A touch shortcut; the list's own button is the way for a screen reader.
      excludeFromSemantics: true,
      onTap: onTap,
      child: ColoredBox(color: colors.inkFixed.withValues(alpha: 0.6)),
    );
  }
}

/// The close button, the running count and Done.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.count,
    required this.onClose,
    required this.onDone,
    this.quiet = false,
    this.showDone = true,
  });

  /// True while the height is wanted for what is below: no count.
  final bool quiet;

  final int count;
  final VoidCallback onClose;
  final VoidCallback? onDone;
  final bool showDone;

  @override
  Widget build(BuildContext context) {
    final close = CameraCloseButton(onClose: onClose);
    final done = PencilButton(
      key: const ValueKey('scan-done'),
      onPressed: onDone,
      label: Strings.scanDone,
    );
    final tag = count == 0 || quiet
        ? null
        : Semantics(
            liveRegion: true,
            child: PencilTag(
              key: const ValueKey('scan-count'),
              label: Strings.scanCount(count),
              hanging: false,
              textSize: AppTextSizes.word,
            ),
          );
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.s),
      // Hidden, not gone: the bar lays out Done as its last child.
      child: _BarLines(
        children: [
          close,
          ?tag,
          Visibility(
            visible: showDone,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: done,
          ),
        ],
      ),
    );
  }
}

/// Close at the left and Done at the right, with the count (the middle child,
/// if any) between them where it fits whole, else on its own line below. Done
/// takes a second line only when it does not fit beside Close, and the count
/// then shares it where it can. Nothing is ever shrunk.
class _BarLines extends MultiChildRenderObjectWidget {
  const _BarLines({required super.children});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBarLines();
}

class _BarParent extends ContainerBoxParentData<RenderBox> {}

class _RenderBarLines extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _BarParent>,
        RenderBoxContainerDefaultsMixin<RenderBox, _BarParent> {
  static const double _gap = AppSpacing.s;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _BarParent) child.parentData = _BarParent();
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final close = firstChild!;
    final done = lastChild!;
    final tag = childCount == 3 ? childAfter(close) : null;
    for (var c = firstChild; c != null; c = childAfter(c)) {
      c.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
    }
    void place(RenderBox child, double x, double y) =>
        (child.parentData! as _BarParent).offset = Offset(x, y);
    final both = close.size.width + _gap + done.size.width <= width;
    final between = width - close.size.width - done.size.width - 2 * _gap;
    final inRow = tag != null && both && tag.size.width <= between;
    var height = math.max(close.size.height, both ? done.size.height : 0.0);
    if (inRow) height = math.max(height, tag.size.height);
    place(close, 0, (height - close.size.height) / 2);
    if (both) {
      place(done, width - done.size.width, (height - done.size.height) / 2);
    } else {
      place(done, width - done.size.width, height + _gap);
      height += _gap + done.size.height;
    }
    if (inRow) {
      place(
        tag,
        close.size.width + _gap + (between - tag.size.width) / 2,
        (height - tag.size.height) / 2,
      );
    } else if (tag != null &&
        !both &&
        tag.size.width + AppSpacing.xs + done.size.width <= width) {
      // Beside Done on its line, so the bar stays at two lines.
      place(tag, 0, height - (done.size.height + tag.size.height) / 2);
    } else if (tag != null) {
      place(tag, (width - tag.size.width) / 2, height + _gap);
      height += _gap + tag.size.height;
    }
    size = constraints.constrain(Size(width, height));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// The preview with the outline.
class _Viewfinder extends StatelessWidget {
  const _Viewfinder({
    required this.gateway,
    required this.locked,
    required this.onSize,
  });

  final CameraGateway gateway;

  /// True while a mug is in the outline and being dealt with: the outline
  /// takes the lamp colour.
  final bool locked;

  /// Told the size of the view, which the live loop maps the outline with.
  final ValueChanged<Size> onSize;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Stack(
      fit: StackFit.expand,
      children: [
        CameraPreviewFill(gateway: gateway),
        LayoutBuilder(
          builder: (context, box) {
            final size = Size(box.maxWidth, box.maxHeight);
            onSize(size);
            final rect = OutlineGeometry.outlineRect(size);
            return Stack(
              children: [
                Positioned.fromRect(
                  rect: rect,
                  child: IgnorePointer(
                    child: MugOutline(
                      width: rect.width,
                      color: locked ? colors.lamp : null,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// The status pill, the strip of likely mugs and the controls: a small gallery
/// button, the shutter, the fake badge. The pill and the strip scroll when
/// they do not fit; the shutter and Gallery always show. While the camera gets
/// ready, "Find by name" always shows too, and the pill's text scrolls.
class _Controls extends StatelessWidget {
  const _Controls({
    required this.busy,
    required this.status,
    required this.strip,
    required this.undo,
    required this.fake,
    required this.onShoot,
    required this.onGallery,
    required this.onStrip,
    required this.onScanAgain,
    required this.onMore,
    required this.onSearch,
    this.onFindByName,
  });

  /// The other way to add a mug where the camera does not recognise one, or is
  /// less sure (no cut-out on this phone); else null.
  final VoidCallback? onFindByName;

  final bool busy;

  /// The pill's text and whether it is the "working" one, or null for none.
  final (String, bool)? status;

  /// The likely mugs to tap, best first, or none.
  final List<Mug> strip;

  /// The Undo chip while the likely mugs show: over them, in the same scroll,
  /// so it covers none of them. Else null.
  final Widget? undo;

  /// A fake matcher is on (a debug build): say so on screen.
  final bool fake;

  /// Null while the camera cannot use a picture: no shutter then.
  final VoidCallback? onShoot;
  final VoidCallback? onGallery;
  final ValueChanged<Mug> onStrip;
  final VoidCallback onScanAgain;
  final VoidCallback onMore;
  final VoidCallback onSearch;

  /// The small shutter: a fallback, not the main way in.
  static const double _shutter = 64;

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, box) => _build(context, box.maxWidth));

  /// Whether Gallery, beside the shutter and its word, has room for its word
  /// on one line.
  bool _galleryFits(BuildContext context, double width) {
    final word = _textWidth(
      context,
      Strings.captureShutter,
      Theme.of(context).textTheme.labelLarge,
    );
    final middle = math.max(_shutter, word + 2 * AppSpacing.s);
    return _buttonWidth(context, Strings.scanGallery, tight: true) +
            AppSpacing.s <=
        (width - middle) / 2;
  }

  Widget _build(BuildContext context, double width) {
    // Large text, or a narrow phone: Gallery gets a line of its own.
    final stacked = _isLarge(context) || !_galleryFits(context, width);
    final gallery = PencilButton(
      key: const ValueKey('scan-gallery'),
      index: 1,
      primary: false,
      // Beside the shutter and its word there is little width.
      tight: true,
      onPressed: onGallery,
      label: Strings.scanGallery,
    );
    final shoot = onShoot;
    final shutter = CaptureShutter(
      enabled: !busy,
      onPressed: shoot ?? () {},
      size: _shutter,
      // Large text leaves little height for the word under it.
      wordBeside: stacked,
    );
    final badge = fake
        // Developer text, English only: a debug build with a fake matcher
        // adds random mugs.
        ? const PencilTag(
            key: ValueKey('scan-fake-badge'),
            label: 'FAKE MATCHER',
            hanging: false,
          )
        : null;
    // Very large text: the likely mugs need the height.
    final compact = strip.isNotEmpty && _isCompact(context);
    final gap = compact ? AppSpacing.xs : AppSpacing.s;
    // And on a narrow screen Gallery goes under them, in the same scroll.
    final galleryScrolls = compact && _isNarrow(context);
    // Not while the likely mugs show: the camera is ready then.
    final find = onFindByName;
    return Padding(
      padding: EdgeInsets.only(bottom: compact ? AppSpacing.s : AppSpacing.l),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        spacing: gap,
        children: [
          if (find == null && (status != null || strip.isNotEmpty))
            Flexible(
              child: ScrollsIfTall(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: gap,
                  children: [
                    ?undo,
                    if (status case (final String text, final bool working))
                      _Pill(text: text, working: working),
                    if (strip.isNotEmpty)
                      _Strip(
                        mugs: strip,
                        onPick: onStrip,
                        onMore: onMore,
                        onSearch: onSearch,
                        onAgain: onScanAgain,
                      ),
                    if (galleryScrolls) gallery,
                  ],
                ),
              ),
            ),
          if (find != null) ...[
            // The card keeps its edges; only its words scroll.
            if (status case (final String text, final bool working))
              Flexible(
                child: _Pill(text: text, working: working, scrolls: true),
              ),
            PencilButton(
              key: const ValueKey('scan-find'),
              glyph: PencilGlyph.search,
              // With no shutter this is the main button.
              primary: shoot == null,
              maxLines: 3,
              onPressed: find,
              label: Strings.addListTitle,
            ),
          ],
          if (stacked || shoot == null) ...[
            ?badge,
            if (shoot != null) shutter,
            if (!galleryScrolls) gallery,
          ] else
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(left: AppSpacing.s),
                      child: gallery,
                    ),
                  ),
                ),
                shutter,
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: badge == null
                        ? null
                        : Padding(
                            padding: const EdgeInsets.only(right: AppSpacing.s),
                            child: badge,
                          ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// The status line of the live view: a hint ("Fit a mug in the outline"),
/// "Hold still", "Looking...", or why the last photo added nothing.
class _Pill extends StatelessWidget {
  const _Pill({
    required this.text,
    required this.working,
    this.scrolls = false,
  });

  final String text;
  final bool working;

  /// True when the card may get less height than its text needs.
  final bool scrolls;

  @override
  Widget build(BuildContext context) {
    final words = Text(
      text,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodyMedium,
    );
    return Semantics(
      liveRegion: true,
      child: PrintedPanel(
        key: ValueKey(
          working
              ? 'scan-working'
              : text == Strings.scanHint || text == Strings.scanHintFill
              ? 'scan-hint'
              : 'scan-notice',
        ),
        // When the words scroll, the margin at the sides scrolls with them: the
        // bar stands in it, clear of the letters.
        padding: EdgeInsets.symmetric(
          horizontal: scrolls ? 0 : AppSpacing.m,
          vertical: AppSpacing.s,
        ),
        child: scrolls
            ? ScrollsIfTall(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
                  child: words,
                ),
              )
            : words,
      ),
    );
  }
}

/// The live strip: the three likeliest mugs as catalog pictures with their
/// names, to tap, "More", "Scan again" and "Search". Frozen: the loop does not look
/// while it shows.
class _Strip extends StatelessWidget {
  const _Strip({
    required this.mugs,
    required this.onPick,
    required this.onMore,
    required this.onSearch,
    required this.onAgain,
  });

  final List<Mug> mugs;
  final ValueChanged<Mug> onPick;
  final VoidCallback onMore;
  final VoidCallback onSearch;
  final VoidCallback onAgain;

  static const double _picture = 56;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final large = _isLarge(context);
    final colors = context.appColors;
    final nameStyle = text.bodySmall?.copyWith(
      color: colors.ink,
      fontWeight: AppFontWeights.label,
    );
    final collection = CollectionScope.of(context);
    Widget tile(Mug mug, Widget child) => PencilCard(
      key: ValueKey('scan-strip-${mug.id}'),
      onTap: () => onPick(mug),
      semanticLabel: [
        mug.localName,
        ?Strings.mugMeta(mug.year, null),
        if (collection.isOwned(mug.id)) Strings.youHaveIt,
      ].join(', '),
      padding: const EdgeInsets.all(AppSpacing.xs),
      // The card says it all already.
      child: ExcludeSemantics(child: child),
    );
    final buttons = [
      PencilButton(
        key: const ValueKey('scan-more'),
        primary: false,
        onPressed: onMore,
        label: Strings.scanMore,
      ),
      PencilButton(
        key: const ValueKey('scan-again'),
        primary: false,
        onPressed: onAgain,
        label: Strings.scanAgain,
      ),
      PencilButton(
        key: const ValueKey('scan-search'),
        primary: false,
        onPressed: onSearch,
        label: Strings.scanSearch,
      ),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
      child: PencilCard(
        key: const ValueKey('scan-strip'),
        carriesText: false,
        padding: EdgeInsets.all(
          _isCompact(context) ? AppSpacing.xs : AppSpacing.s,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: large
              ? CrossAxisAlignment.stretch
              : CrossAxisAlignment.center,
          spacing: large && !_isCompact(context) ? AppSpacing.s : AppSpacing.xs,
          children: [
            // A screen reader hears the likeliest name with it.
            Semantics(
              liveRegion: true,
              label: '${Strings.scanMaybe} ${mugs.first.localName}',
              child: ExcludeSemantics(
                child: Text(
                  Strings.scanMaybe,
                  textAlign: TextAlign.center,
                  style: _tight(context, text.labelLarge),
                ),
              ),
            ),
            if (large) ...[
              for (final mug in mugs)
                tile(
                  mug,
                  Row(
                    spacing: AppSpacing.s,
                    children: [
                      CatalogMugImage(mug: mug, size: _picture),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            WholeName(
                              mug.localName,
                              joints: mug.nameJoints,
                              style: nameStyle,
                            ),
                            // Tells two versions of one name apart.
                            if (Strings.mugMeta(mug.year, null)
                                case final String year)
                              Text(year, style: text.bodySmall),
                            if (collection.isOwned(mug.id))
                              _Owned(style: nameStyle),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ...buttons,
            ] else ...[
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.s,
                children: [
                  for (final mug in mugs)
                    Flexible(
                      child: tile(
                        mug,
                        SizedBox(
                          width: _picture + AppSpacing.xl,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CatalogMugImage(mug: mug, size: _picture),
                              WholeName(
                                mug.localName,
                                joints: mug.nameJoints,
                                align: TextAlign.center,
                                style: nameStyle,
                              ),
                              if (Strings.mugMeta(mug.year, null)
                                  case final String year)
                                Text(
                                  year,
                                  textAlign: TextAlign.center,
                                  style: text.bodySmall,
                                ),
                              if (collection.isOwned(mug.id))
                                _Owned(style: nameStyle, centred: true),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpacing.s,
                runSpacing: AppSpacing.xs,
                children: buttons,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// [text] in [style] as a [Text] here would lay it out.
TextPainter _paint(
  BuildContext context,
  String text,
  TextStyle? style, {
  double maxWidth = double.infinity,
  int? maxLines,
}) => TextPainter(
  text: TextSpan(
    text: text,
    style: DefaultTextStyle.of(context).style.merge(style),
  ),
  textDirection: Directionality.of(context),
  textScaler: MediaQuery.textScalerOf(context),
  maxLines: maxLines,
)..layout(maxWidth: maxWidth);

/// The width of [text] on one line.
double _textWidth(BuildContext context, String text, TextStyle? style) {
  final painter = _paint(context, text, style);
  final width = painter.width;
  painter.dispose();
  return width;
}

/// The least width at which no word of [text] breaks.
double _longestWord(BuildContext context, String text, TextStyle? style) {
  final painter = _paint(context, text, style);
  final width = painter.minIntrinsicWidth.ceilToDouble();
  painter.dispose();
  return width;
}

/// Whether [text] shows whole in [maxLines] lines of [width], broken only
/// between words.
bool _fitsLines(
  BuildContext context,
  String text,
  TextStyle? style,
  double width,
  int maxLines,
) {
  if (width <= 0 || _longestWord(context, text, style) > width) return false;
  final painter = _paint(
    context,
    text,
    style,
    maxWidth: width,
    maxLines: maxLines,
  );
  final fits = !painter.didExceedMaxLines;
  painter.dispose();
  return fits;
}

/// The least width at which a [PencilButton] keeps [label] on one line.
double _buttonWidth(
  BuildContext context,
  String label, {
  bool tight = false,
  double least = AppSizes.tap * 2,
}) {
  final sides = PencilButton.sides(context, tight: tight).horizontal;
  final word = _textWidth(
    context,
    label,
    pencilLabelStyle(
      context,
      AppTextSizes.button,
      context.pencil.colors.ink,
      weight: AppFontWeights.title,
    ),
  );
  return math.max(least, word + sides);
}

/// What the scan is doing ("looking for your mug") or why it added nothing, on
/// a card above the buttons. Drawn over the camera view and over the problem
/// view alike, so the gallery path always has feedback.
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.text, required this.working});

  final String text;
  final bool working;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.only(
          left: AppSpacing.m,
          right: AppSpacing.m,
          bottom: AppSizes.shutter + AppSpacing.l * 2,
        ),
        child: _StatusCard(text: text, working: working),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.text, required this.working, this.joints});

  final String text;

  /// Of the mug that [text] names, or null if it names none.
  final List<String>? joints;
  final bool working;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: PrintedPanel(
      key: working
          ? const ValueKey('scan-working')
          : const ValueKey('scan-notice'),
      tint: working ? null : PencilTint.heart,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.s,
      ),
      child: joints == null
          ? Text(
              text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            )
          : WholeName(
              text,
              joints: joints!,
              align: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
    ),
  );
}

/// "Added X" with a small picture and the Undo button. It stays a few seconds
/// ([MotionSpecs.noteHoldUndo]); the screen drops it, no animation.
class _UndoChip extends StatelessWidget {
  const _UndoChip({
    required this.mug,
    required this.copy,
    required this.onUndo,
  });

  final Mug mug;
  final bool copy;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    final message = copy
        ? Strings.scanCopyAdded(mug.localName)
        : Strings.scanAdded(mug.localName);
    final large = _isLarge(context);
    final style = _tight(context, Theme.of(context).textTheme.labelLarge);
    final gap = _isCompact(context) ? AppSpacing.xs : AppSpacing.s;
    const picture = 48.0;
    Widget words(TextAlign align) => ExcludeSemantics(
      child: WholeName(
        message,
        joints: mug.nameJoints,
        align: align,
        style: style,
      ),
    );
    final undo = PencilButton(
      key: const ValueKey('scan-undo'),
      label: Strings.undo,
      primary: false,
      onPressed: onUndo,
    );
    return Semantics(
      liveRegion: true,
      container: true,
      label: message,
      child: PencilCard(
        key: const ValueKey('scan-undo-chip'),
        tint: PencilTint.lamp,
        carriesText: false,
        padding: EdgeInsets.all(gap),
        child: LayoutBuilder(
          builder: (context, box) {
            // Beside the words only when they then show whole in two lines.
            final beside =
                !large &&
                _fitsLines(
                  context,
                  message,
                  style,
                  box.maxWidth -
                      picture -
                      2 * AppSpacing.s -
                      _buttonWidth(context, Strings.undo),
                  2,
                );
            // Else Undo goes under the words, which get the whole width.
            if (!beside) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                spacing: gap,
                children: [words(TextAlign.center), undo],
              );
            }
            return Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.s,
              children: [
                ExcludeSemantics(
                  child: MugPicture(mug: mug, size: picture),
                ),
                Flexible(child: words(TextAlign.start)),
                undo,
              ],
            );
          },
        ),
      ),
    );
  }
}

/// "You have it" under a likely mug: the tick and the words.
class _Owned extends StatelessWidget {
  const _Owned({required this.style, this.centred = false});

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
class _ChoiceSheet extends StatefulWidget {
  const _ChoiceSheet({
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
  State<_ChoiceSheet> createState() => _ChoiceSheetState();
}

class _ChoiceSheetState extends State<_ChoiceSheet> {
  static const double _picture = 64;

  bool _own = false;

  @override
  Widget build(BuildContext context) {
    final mugs = widget.mugs;
    final collection = CollectionScope.of(context);
    final text = Theme.of(context).textTheme;
    final height = MediaQuery.sizeOf(context).height;
    final large = _isLarge(context);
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
                        Semantics(
                          header: true,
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
                                          child: _Owned(style: text.bodySmall),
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
class _SearchSheet extends StatefulWidget {
  const _SearchSheet({required this.onPick, required this.onClose});

  final ValueChanged<Mug> onPick;
  final VoidCallback onClose;

  @override
  State<_SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends State<_SearchSheet> {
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
    final large = _isLarge(context);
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
