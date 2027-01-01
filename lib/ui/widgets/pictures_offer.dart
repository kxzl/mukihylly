// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../config.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../catalog_refresh_scope.dart';
import '../collection_scope.dart';
import '../image_pack_scope.dart';
import '../pencil/pencil.dart';
import '../screens/settings/printed_panel.dart';
import 'download_block.dart';

/// The offer of the mug pictures while the mugs are drawings: on My mugs
/// (under the buttons of the empty shelf, else under the first step) and at the
/// top of Missing and of Find a mug. "No thanks" takes them all away for good; the pictures stay in Settings. Never shown in a build without
/// catalog pictures or with them switched off. After a download it saw, it
/// says that they are here until the page is left.
class PicturesOffer extends StatefulWidget {
  const PicturesOffer.shelf({super.key}) : _place = _Place.shelf;
  const PicturesOffer.emptyShelf({super.key}) : _place = _Place.emptyShelf;
  const PicturesOffer.missing({super.key}) : _place = _Place.missing;
  const PicturesOffer.find({super.key}) : _place = _Place.find;

  final _Place _place;

  /// The widest the offer gets on a large screen.
  static const double maxWidth = 480;

  @override
  State<PicturesOffer> createState() => _PicturesOfferState();
}

enum _Place { shelf, emptyShelf, missing, find }

class _PicturesOfferState extends State<PicturesOffer> {
  bool _ran = false;
  bool _arrived = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Another page covers this one: "they are here" has been seen.
    if (!TickerMode.valuesOf(context).enabled && _arrived) {
      _ran = false;
      _arrived = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pack = ImagePackScope.of(context);
    final refresh = CatalogRefreshScope.of(context);
    final state = pack.value;
    final bytes = refresh.manifest?.images?.bytes;
    final here = state.installedVersion != null;
    _ran |= state.downloading && TickerMode.valuesOf(context).enabled;
    _arrived = _ran && here && !state.downloading;
    if (!AppConfig.catalogPictures ||
        !refresh.imagesEnabled ||
        pack.restoring ||
        (here && !_arrived) ||
        (!here && !state.downloading && bytes == null) ||
        CollectionScope.of(context).settings.picturesOfferDismissed) {
      return const SizedBox.shrink();
    }
    // On My mugs and Missing it asks on a panel of its own; on Find the button
    // says it all, so the search stays high on the page.
    final place = widget._place;
    final onShelf = place != _Place.find;
    final id = switch (place) {
      _Place.shelf || _Place.emptyShelf => 'shelf-pictures',
      _Place.missing => 'missing-pictures',
      _Place.find => 'find-pictures',
    };
    final size = bytes == null ? null : Strings.fileSize(bytes);
    final block = DownloadBlock(
      id: id,
      downloading: state.downloading,
      percent: state.percent,
      onStop: pack.cancel,
      // An offer stands on a page with its own use: nothing more to explain.
      meanwhile: false,
      line: onShelf ? Strings.picturesOffer : null,
      problem: downloadProblem(state.failure),
      done: here ? Strings.picturesHere : null,
      get: here || size == null
          ? null
          : onShelf
          ? Strings.picturesGetShort(size)
          : Strings.picturesGet(size),
      bytes: bytes,
      onGet: pack.download,
      // The red buttons of Find are "I have this mug".
      primary: onShelf,
      second: here
          ? null
          : PencilButton(
              key: ValueKey('$id-no'),
              label: Strings.picturesNoThanks,
              primary: false,
              tight: true,
              index: 1,
              maxLines: 3,
              onPressed: () => CollectionScope.storeOf(
                context,
              ).updateSettings((s) => s.copyWith(picturesOfferDismissed: true)),
            ),
    );
    return Padding(
      padding: switch (place) {
        _Place.shelf => const EdgeInsets.fromLTRB(
          AppSpacing.m,
          0,
          AppSpacing.m,
          AppSpacing.l,
        ),
        // The empty shelf has its own sides.
        _Place.emptyShelf => const EdgeInsets.only(top: AppSpacing.m),
        _Place.missing => const EdgeInsets.fromLTRB(
          AppSpacing.m,
          AppSpacing.s,
          AppSpacing.m,
          0,
        ),
        _Place.find => const EdgeInsets.only(bottom: AppSpacing.sm),
      },
      child: Align(
        alignment: place == _Place.emptyShelf
            ? Alignment.center
            : AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: PicturesOffer.maxWidth),
          child: Semantics(
            container: true,
            child: onShelf
                ? PrintedPanel(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: block,
                  )
                : block,
          ),
        ),
      ),
    );
  }
}
