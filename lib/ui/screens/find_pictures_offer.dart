// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/download_failure.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../catalog_refresh_scope.dart';
import '../collection_scope.dart';
import '../image_pack_scope.dart';
import '../pencil/pencil.dart';
import '../ui_scale.dart';

/// The row at the top of Find a mug that offers the catalog pictures, with
/// their size. It is gone once they are on the phone, or once the user says
/// "Not now" (they stay in Settings). Never shown in a build without catalog
/// pictures, or when the server has them switched off.
class FindPicturesOffer extends StatelessWidget {
  const FindPicturesOffer({super.key});

  @override
  Widget build(BuildContext context) {
    final pack = ImagePackScope.of(context);
    final refresh = CatalogRefreshScope.of(context);
    final bytes = refresh.manifest?.images?.bytes;
    final state = pack.value;
    if (state.installedVersion != null ||
        bytes == null ||
        !refresh.imagesEnabled ||
        CollectionScope.of(context).settings.picturesOfferDismissed) {
      return const SizedBox.shrink();
    }
    final text = Theme.of(context).textTheme.bodyLarge;
    final failure = state.failure;
    final roomy = UiScale.isRoomy(context);
    final get = PencilButton(
      key: const ValueKey('find-pictures-get'),
      label: Strings.findGetPictures(Strings.fileSize(bytes)),
      primary: false,
      maxLines: 3,
      onPressed: pack.download,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.s,
        children: [
          if (state.downloading)
            Text(
              state.percent == null
                  ? Strings.scanGettingNoSize
                  : Strings.picturesGetting(state.percent!),
              style: text,
            )
          else if (failure != null)
            Text(switch (failure) {
              DownloadFailure.offline => Strings.scanOffline,
              DownloadFailure.noSpace => Strings.scanNoSpace,
              DownloadFailure.other => Strings.scanFailed,
            }, style: text),
          // One row; with large text "Not now" goes under, as the words need
          // the width.
          if (state.downloading)
            PencilButton(
              key: const ValueKey('find-pictures-stop'),
              label: Strings.picturesStop,
              primary: false,
              maxLines: 3,
              onPressed: pack.cancel,
            )
          else
            Flex(
              direction: roomy ? Axis.vertical : Axis.horizontal,
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: roomy
                  ? CrossAxisAlignment.stretch
                  : CrossAxisAlignment.center,
              spacing: AppSpacing.s,
              children: [
                if (roomy) get else Expanded(child: get),
                PencilButton(
                  key: const ValueKey('find-pictures-no'),
                  label: Strings.findPicturesNotNow,
                  primary: false,
                  tight: true,
                  index: 1,
                  onPressed: () => CollectionScope.storeOf(context)
                      .updateSettings(
                        (s) => s.copyWith(picturesOfferDismissed: true),
                      ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
