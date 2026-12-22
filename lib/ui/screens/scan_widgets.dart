// The widgets of the scan screen. They hold no state of the live loop.
part of 'scan_screen.dart';

/// The close button, the running count and Done.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.count,
    required this.onClose,
    required this.onDone,
  });

  final int count;
  final VoidCallback onClose;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s),
        child: Row(
          spacing: AppSpacing.s,
          children: [
            CameraCloseButton(onClose: onClose),
            Expanded(
              child: count == 0
                  ? const SizedBox.shrink()
                  : Center(
                      heightFactor: 1,
                      child: Semantics(
                        liveRegion: true,
                        child: PencilTag(
                          key: const ValueKey('scan-count'),
                          label: Strings.scanCount(count),
                          hanging: false,
                        ),
                      ),
                    ),
            ),
            PencilButton(
              key: const ValueKey('scan-done'),
              onPressed: onDone,
              label: Strings.scanDone,
            ),
          ],
        ),
      ),
    );
  }
}

/// The preview with the outline, the status pill, the strip of likely mugs and
/// the controls: a small gallery button, a small shutter, the fake badge.
class _Viewfinder extends StatelessWidget {
  const _Viewfinder({
    required this.gateway,
    required this.busy,
    required this.status,
    required this.strip,
    required this.locked,
    required this.fake,
    required this.onSize,
    required this.onShoot,
    required this.onGallery,
    required this.onStrip,
    required this.onScanAgain,
    required this.onMore,
    required this.onSearch,
  });

  final CameraGateway gateway;
  final bool busy;

  /// The pill's text and whether it is the "working" one, or null for none.
  final (String, bool)? status;

  /// The likely mugs to tap, best first, or none.
  final List<Mug> strip;

  /// True while a mug is in the outline and being dealt with: the outline
  /// takes the lamp colour.
  final bool locked;

  /// A fake matcher is on (a debug build): say so on screen.
  final bool fake;

  /// Told the size of the view, which the live loop maps the outline with.
  final ValueChanged<Size> onSize;
  final VoidCallback onShoot;
  final VoidCallback? onGallery;
  final ValueChanged<Mug> onStrip;
  final VoidCallback onScanAgain;
  final VoidCallback onMore;
  final VoidCallback onSearch;

  /// The small shutter: a fallback, not the main way in.
  static const double _shutter = 48;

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
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.l),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.s,
              children: [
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
                SizedBox(
                  height: _shutter,
                  child: Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(left: AppSpacing.s),
                            child: PencilButton(
                              key: const ValueKey('scan-gallery'),
                              index: 1,
                              primary: false,
                              onPressed: onGallery,
                              label: Strings.scanGallery,
                            ),
                          ),
                        ),
                      ),
                      CaptureShutter(
                        enabled: !busy,
                        onPressed: onShoot,
                        size: _shutter,
                      ),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: fake
                              ? const Padding(
                                  padding: EdgeInsets.only(right: AppSpacing.s),
                                  // Developer text, English only: a debug
                                  // build with a fake matcher adds random mugs.
                                  child: PencilTag(
                                    key: ValueKey('scan-fake-badge'),
                                    label: 'FAKE MATCHER',
                                    hanging: false,
                                  ),
                                )
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The status line of the live view: a hint ("Fit a mug in the outline"),
/// "Hold still", "Looking...", or why the last photo added nothing.
class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.working});

  final String text;
  final bool working;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: PencilCard(
        key: ValueKey(
          working
              ? 'scan-working'
              : text == Strings.scanHint
              ? 'scan-hint'
              : 'scan-notice',
        ),
        carriesText: false,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.s,
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
      child: PencilCard(
        key: const ValueKey('scan-strip'),
        carriesText: false,
        padding: const EdgeInsets.all(AppSpacing.s),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.xs,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(Strings.scanMaybe, style: text.labelLarge),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.s,
              children: [
                for (final mug in mugs)
                  Flexible(
                    child: PencilCard(
                      key: ValueKey('scan-strip-${mug.id}'),
                      onTap: () => onPick(mug),
                      semanticLabel: mug.localName,
                      padding: const EdgeInsets.all(AppSpacing.xs),
                      child: SizedBox(
                        width: _picture + AppSpacing.m,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CatalogMugImage(mug: mug, size: _picture),
                            Text(
                              mug.localName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: text.labelSmall,
                            ),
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
              children: [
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
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// "Is this the right mug?": the user's own cut-out on one side and the
/// catalog picture on the other, the name, year and series, "Yes, add" and
/// "No". A dimmed screen behind; nothing happens until one is tapped.
class _ConfirmCard extends StatelessWidget {
  const _ConfirmCard({
    required this.data,
    required this.onYes,
    required this.onNo,
    required this.onOwn,
  });

  final _Confirm data;
  final VoidCallback onYes;
  final VoidCallback onNo;

  /// "Add with my photo": the optional extra; "Yes, add" uses the catalog
  /// picture.
  final VoidCallback onOwn;

  static const double _picture = 132;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final mug = data.mug;
    final meta = Strings.mugMeta(mug.year, mug.localSeries);
    Widget side(String label, Widget picture) => Column(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.xs,
      children: [
        SizedBox(width: _picture, height: _picture, child: picture),
        Text(label, style: text.labelMedium),
      ],
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: colors.inkFixed.withValues(alpha: 0.6)),
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.s),
            child: PencilCard(
              key: const ValueKey('scan-confirm'),
              carriesText: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.s,
                children: [
                  // Read out when the card opens: the question with the name,
                  // so a screen reader user hears which mug it is about.
                  Semantics(
                    key: const ValueKey('scan-confirm-question'),
                    header: true,
                    liveRegion: true,
                    label: Strings.scanConfirmSpoken(mug.localName),
                    child: ExcludeSemantics(
                      child: Text(
                        Strings.scanConfirmTitle,
                        textAlign: TextAlign.center,
                        style: text.titleMedium,
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      side(
                        Strings.scanConfirmYours,
                        _CutoutView(
                          key: const ValueKey('scan-confirm-yours'),
                          image: data.cutout,
                          png: data.png,
                        ),
                      ),
                      side(
                        Strings.scanConfirmCatalog,
                        CatalogMugImage(
                          key: const ValueKey('scan-confirm-catalog'),
                          mug: mug,
                          size: _picture,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    mug.localName,
                    textAlign: TextAlign.center,
                    style: text.titleSmall,
                  ),
                  if (meta != null)
                    Text(
                      meta,
                      textAlign: TextAlign.center,
                      style: text.bodySmall,
                    ),
                  SuggestedPrice(
                    key: const ValueKey('scan-confirm-price'),
                    mug: mug,
                    textAlign: TextAlign.center,
                    style: text.bodyMedium,
                  ),
                  Row(
                    spacing: AppSpacing.s,
                    children: [
                      Expanded(
                        child: PencilButton(
                          key: const ValueKey('scan-confirm-no'),
                          index: 1,
                          primary: false,
                          onPressed: onNo,
                          label: Strings.scanConfirmNo,
                        ),
                      ),
                      Expanded(
                        child: PencilButton(
                          key: const ValueKey('scan-confirm-yes'),
                          onPressed: onYes,
                          label: Strings.scanConfirmYes,
                        ),
                      ),
                    ],
                  ),
                  PencilButton(
                    key: const ValueKey('scan-confirm-own'),
                    index: 2,
                    primary: false,
                    onPressed: onOwn,
                    label: Strings.scanConfirmOwn,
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

/// A cut-out picture from plain pixels, drawn fitted in its box. It turns the
/// pixels into an engine image once, off the UI thread.
class _CutoutView extends StatefulWidget {
  const _CutoutView({super.key, this.image, this.png})
    : assert(image != null || png != null);

  /// Plain pixels, or a finished PNG.
  final RgbaImage? image;
  final Uint8List? png;

  @override
  State<_CutoutView> createState() => _CutoutViewState();
}

class _CutoutViewState extends State<_CutoutView> {
  ui.Image? _image;
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    final src = widget.image;
    if (src == null) return;
    unawaited(_load(src));
  }

  /// The engine reads the pixels premultiplied. Up to 640x640 pixels: done
  /// in slices between frames, not in one block in initState.
  Future<void> _load(RgbaImage src) async {
    final px = Uint8List.fromList(src.pixels);
    // About 1 ms of work per frame; 640x640 takes 4 frames.
    const slice = 4 * 131072;
    for (var start = 0; start < px.length; start += slice) {
      if (_gone) return;
      final end = start + slice < px.length ? start + slice : px.length;
      for (var i = start; i < end; i += 4) {
        final a = px[i + 3];
        if (a == 255) continue;
        px[i] = px[i] * a ~/ 255;
        px[i + 1] = px[i + 1] * a ~/ 255;
        px[i + 2] = px[i + 2] * a ~/ 255;
      }
      if (end < px.length) await SchedulerBinding.instance.endOfFrame;
    }
    if (_gone) return;
    ui.decodeImageFromPixels(
      px,
      src.width,
      src.height,
      ui.PixelFormat.rgba8888,
      (image) {
        if (_gone) {
          image.dispose();
        } else {
          setState(() => _image = image);
        }
      },
    );
  }

  @override
  void dispose() {
    _gone = true;
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final png = widget.png;
    if (png != null) return Image.memory(png, fit: BoxFit.contain);
    final image = _image;
    return image == null
        ? const SizedBox.shrink()
        : RawImage(image: image, fit: BoxFit.contain);
  }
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
        child: Semantics(
          liveRegion: true,
          child: PencilCard(
            key: working
                ? const ValueKey('scan-working')
                : const ValueKey('scan-notice'),
            carriesText: false,
            tint: working ? null : PencilTint.heart,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.m,
              vertical: AppSpacing.s,
            ),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ),
      ),
    );
  }
}

/// "Added X" with a small picture and the Undo tab. It stays a few seconds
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
    return Semantics(
      liveRegion: true,
      container: true,
      label: message,
      child: PencilCard(
        key: const ValueKey('scan-undo-chip'),
        tint: PencilTint.lamp,
        carriesText: false,
        padding: const EdgeInsets.all(AppSpacing.s),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.s,
          children: [
            ExcludeSemantics(child: MugPicture(mug: mug, size: 48)),
            Flexible(
              child: ExcludeSemantics(
                child: Text(
                  message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
            ),
            PencilButton(
              key: const ValueKey('scan-undo'),
              pullTab: true,
              label: Strings.undo,
              onPressed: onUndo,
            ),
          ],
        ),
      ),
    );
  }
}

/// The list of likely mugs: a dimmed screen with a card at the bottom, one
/// row per mug (the catalog cut-out, the name, the year) and "None of these".
class _ChoiceSheet extends StatelessWidget {
  const _ChoiceSheet({
    required this.mugs,
    required this.onPick,
    required this.onNone,
  });

  final List<Mug> mugs;
  final ValueChanged<Mug> onPick;
  final VoidCallback onNone;

  static const double _picture = 64;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final height = MediaQuery.sizeOf(context).height;
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          key: const ValueKey('scan-scrim'),
          behavior: HitTestBehavior.opaque,
          // A touch shortcut for "None of these"; that button is the way
          // for a screen reader.
          excludeFromSemantics: true,
          onTap: onNone,
          child: ColoredBox(color: colors.inkFixed.withValues(alpha: 0.6)),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: height * 0.8),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.s),
              child: PencilCard(
                key: const ValueKey('scan-sheet'),
                carriesText: false,
                child: SingleChildScrollView(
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
                      for (var i = 0; i < mugs.length; i++)
                        PencilCard(
                          key: ValueKey('scan-choice-${mugs[i].id}'),
                          index: i,
                          onTap: () => onPick(mugs[i]),
                          semanticLabel: mugs[i].localName,
                          padding: const EdgeInsets.all(AppSpacing.s),
                          child: Row(
                            spacing: AppSpacing.m,
                            children: [
                              CatalogMugImage(mug: mugs[i], size: _picture),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      mugs[i].localName,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: text.bodyLarge,
                                    ),
                                    if (Strings.mugMeta(
                                          mugs[i].year,
                                          mugs[i].localSeries,
                                        )
                                        case final String meta)
                                      Text(meta, style: text.bodySmall),
                                    SuggestedPrice(
                                      key: ValueKey('scan-price-${mugs[i].id}'),
                                      mug: mugs[i],
                                      style: text.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      PencilButton(
                        key: const ValueKey('scan-none'),
                        index: 1,
                        primary: false,
                        onPressed: onNone,
                        label: Strings.scanNone,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The search of the whole catalog by name, from the strip: a dimmed screen
/// with a card at the bottom, the search field, the matching mugs (built
/// lazily) and "Back".
class _SearchSheet extends StatefulWidget {
  const _SearchSheet({required this.onPick, required this.onClose});

  final ValueChanged<Mug> onPick;
  final VoidCallback onClose;

  @override
  State<_SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends State<_SearchSheet> {
  String _query = '';

  static const double _picture = 48;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final height = MediaQuery.sizeOf(context).height;
    final lower = _query.trim().toLowerCase();
    final all = CatalogScope.of(context).catalog?.mugs ?? const <Mug>[];
    final shown = lower.isEmpty
        ? all
        : [
            for (final m in all)
              if (m.nameContains(lower)) m,
          ];
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          // A touch shortcut for "Back"; that button is the way for a screen
          // reader.
          excludeFromSemantics: true,
          onTap: widget.onClose,
          child: ColoredBox(color: colors.inkFixed.withValues(alpha: 0.6)),
        ),
        Align(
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
                    Semantics(
                      header: true,
                      child: Text(
                        Strings.scanSearchTitle,
                        textAlign: TextAlign.center,
                        style: text.titleMedium,
                      ),
                    ),
                    PencilTextField(
                      key: const ValueKey('scan-search-field'),
                      hint: Strings.searchHint,
                      textInputAction: TextInputAction.search,
                      onChanged: (q) => setState(() => _query = q),
                    ),
                    Expanded(
                      child: shown.isEmpty
                          ? Center(
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  Strings.scanSearchEmpty,
                                  style: text.bodyMedium,
                                ),
                              ),
                            )
                          : ListView.builder(
                              itemCount: shown.length,
                              itemBuilder: (context, i) {
                                final mug = shown[i];
                                return Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: AppSpacing.xs,
                                  ),
                                  child: PencilCard(
                                    key: ValueKey('scan-search-${mug.id}'),
                                    onTap: () => widget.onPick(mug),
                                    semanticLabel: mug.localName,
                                    padding: const EdgeInsets.all(
                                      AppSpacing.xs,
                                    ),
                                    child: Row(
                                      spacing: AppSpacing.s,
                                      children: [
                                        CatalogMugImage(
                                          mug: mug,
                                          size: _picture,
                                        ),
                                        Expanded(
                                          child: Text(
                                            mug.localName,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: text.bodyLarge,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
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
        ),
      ],
    );
  }
}
