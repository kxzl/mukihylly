import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../config.dart';
import '../../strings.dart';
import '../catalog_refresh_scope.dart';
import '../collection_scope.dart';
import '../image_pack_scope.dart';
import '../motion/sticky_note_toast.dart';
import '../pencil/pencil.dart';
import 'download_block.dart';

/// Sits once in Home and asks, once, if the user wants the mug pictures while
/// the mugs are drawings. It comes when the size of the pictures is known (the
/// list of mugs has said it), and waits while another page, a dialog or a slip
/// is up. "Not now", Back and a tap outside leave the offers on the pages
/// ([PicturesOffer]); "Get" starts the download they show.
class PicturesAskHost extends StatefulWidget {
  const PicturesAskHost({super.key, required this.child, this.wait = false});

  final Widget child;

  /// True on a page that cannot show how a download goes: ask later.
  final bool wait;

  /// A moment for the page to stand up first; before the other notes of Home.
  static const Duration delay = Duration(milliseconds: 500);

  /// How soon it looks again while a slip is up.
  static const Duration retry = Duration(seconds: 1);

  /// Off in widget tests, on in the app, like the other notes. A test sets it.
  static bool? enabled;

  static bool get _on =>
      enabled ?? WidgetsBinding.instance is WidgetsFlutterBinding;

  @override
  State<PicturesAskHost> createState() => _PicturesAskHostState();
}

class _PicturesAskHostState extends State<PicturesAskHost> {
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Looks again when the pictures' state, the list of mugs or the settings
    // change, and when Home comes back on top.
    CatalogRefreshScope.of(context);
    ImagePackScope.of(context);
    CollectionScope.of(context);
    ModalRoute.isCurrentOf(context);
    _look();
  }

  @override
  void didUpdateWidget(PicturesAskHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    _look();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// The size to name in the question, or null when it is not to be asked.
  int? _due() {
    if (widget.wait || !AppConfig.catalogPictures) return null;
    final store = CollectionScope.storeOf(context);
    final settings = store.value.settings;
    if (!store.value.loaded || store.readOnly || store.keptBadFile) return null;
    if (settings.picturesAsked || settings.picturesOfferDismissed) return null;
    final refresh = CatalogRefreshScope.readOf(context);
    final pack = ImagePackScope.readOf(context);
    final state = pack.value;
    // A failed download was asked for by hand: the offer says why.
    if (!refresh.imagesEnabled ||
        pack.restoring ||
        state.installedVersion != null ||
        state.downloading ||
        state.failure != null) {
      return null;
    }
    return refresh.manifest?.images?.bytes;
  }

  void _look() {
    if (!PicturesAskHost._on || (_timer?.isActive ?? false)) return;
    if (_due() != null) _timer = Timer(PicturesAskHost.delay, _ask);
  }

  Future<void> _ask() async {
    if (!mounted) return;
    final bytes = _due();
    if (bytes == null) return;
    // Under a page or a dialog: [didChangeDependencies] comes when it leaves.
    if (ModalRoute.of(context)?.isCurrent == false) return;
    if (StickyNoteToast.isShowing(context)) {
      _timer = Timer(PicturesAskHost.retry, _ask);
      return;
    }
    final pack = ImagePackScope.readOf(context);
    // Marked first, so the question can never come twice.
    CollectionScope.storeOf(context)
        .updateSettings((s) => s.copyWith(picturesAsked: true));
    final get = await showPencilDialog<bool>(
      context,
      builder: (context) => PencilNoteDialog(
        title: Strings.picturesOfferTitle,
        content: Text(Strings.picturesAskBody),
        actions: [
          PencilButton(
            key: const ValueKey('ask-pictures-get'),
            label: Strings.picturesGetShort(Strings.fileSize(bytes)),
            maxLines: 4,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          PencilButton(
            key: const ValueKey('ask-pictures-no'),
            label: Strings.picturesNotNow,
            primary: false,
            index: 1,
            maxLines: 3,
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
    if (get != true || !mounted) return;
    if (await mayDownload(context, bytes)) unawaited(pack.download());
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
