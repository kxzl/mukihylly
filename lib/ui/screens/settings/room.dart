// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../config.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../collection_scope.dart';
import '../../image_pack_scope.dart';
import '../../pencil/pencil.dart';
import '../../recognition_files_scope.dart';
import '../../routes.dart';
import '../../scene_pack_scope.dart';
import '../../widgets/sub_page.dart';
import 'note_row.dart';
import 'printed_panel.dart';

/// The last row of "Pictures and camera", with its rule above: the way to
/// remove downloads. Nothing while there is nothing to remove.
class RoomRow extends StatelessWidget {
  const RoomRow({super.key});

  @override
  Widget build(BuildContext context) {
    final pictures =
        AppConfig.catalogPictures &&
        ImagePackScope.of(context).value.installedVersion != null;
    final scenes = ScenePackScope.of(context).value.installedVersion != null;
    final camera = RecognitionFilesScope.of(context).value.installed;
    if (!pictures && !scenes && !camera) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PrintedRule(),
        NoteRow(
          key: const ValueKey('room-row'),
          title: Strings.roomTitle,
          state: AppConfig.catalogPictures
              ? Strings.roomState
              : Strings.roomStateNoPictures,
          onTap: () => Navigator.of(context).pushNamed(AppRoutes.room),
        ),
      ],
    );
  }
}

/// "Make room on the phone": each download on the phone with its Remove
/// button, which asks first.
class RoomScreen extends StatelessWidget {
  const RoomScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pictures = ImagePackScope.of(context);
    final scenes = ScenePackScope.of(context);
    final camera = RecognitionFilesScope.of(context);
    final rows = <Widget>[
      if (AppConfig.catalogPictures && pictures.value.installedVersion != null)
        _Kept(
          id: 'room-pictures',
          title: Strings.picturesTitle,
          busy: pictures.value.downloading,
          error: pictures.value.error,
          remove: Strings.picturesRemove,
          askTitle: Strings.picturesRemoveAskTitle,
          ask: Strings.picturesRemoveAsk,
          onRemove: () {
            // Removed on purpose: My mugs does not offer them again.
            CollectionScope.storeOf(
              context,
            ).updateSettings((s) => s.copyWith(picturesOfferDismissed: true));
            pictures.remove();
          },
        ),
      if (scenes.value.installedVersion != null)
        _Kept(
          id: 'room-scenes',
          title: Strings.scenePackTitle,
          busy: scenes.value.downloading,
          error: scenes.value.error,
          remove: Strings.scenesRemove,
          askTitle: Strings.scenePackRemoveAskTitle,
          ask: Strings.scenePackRemoveAsk,
          onRemove: scenes.remove,
        ),
      if (camera.value.installed)
        _Kept(
          id: 'room-camera',
          title: Strings.quickScanTitle,
          busy: camera.value.downloading,
          error: camera.value.error,
          remove: Strings.cameraRemove,
          askTitle: Strings.quickScanRemoveAskTitle,
          ask: Strings.quickScanRemoveAsk,
          onRemove: camera.remove,
        ),
    ];
    if (rows.isEmpty) {
      rows.add(
        NoteRow(
          title: Strings.roomEmpty,
          actions: [
            PencilButton(
              key: const ValueKey('room-back'),
              label: Strings.roomBack,
              maxLines: 3,
              onPressed: () => AppRoutes.back(context),
            ),
          ],
        ),
      );
    }
    return SubPage.slivers(
      title: Strings.roomTitle,
      slivers: [
        SliverList.separated(
          itemCount: rows.length,
          itemBuilder: (context, index) => rows[index],
          separatorBuilder: (context, index) => const PrintedRule(),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.l)),
      ],
    );
  }
}

class _Kept extends StatelessWidget {
  const _Kept({
    required this.id,
    required this.title,
    required this.busy,
    required this.error,
    required this.remove,
    required this.askTitle,
    required this.ask,
    required this.onRemove,
  });

  final String id;
  final String title;

  /// A newer one is coming in: nothing is removed meanwhile.
  final bool busy;
  final String? error;
  final String remove;
  final String askTitle;
  final String ask;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => NoteRow(
    title: title,
    state: busy
        ? Strings.picturesDownloadingNoSize
        : Strings.picturesDownloaded,
    error: error,
    actions: [
      if (!busy)
        PencilButton(
          key: ValueKey('$id-remove'),
          label: remove,
          primary: false,
          maxLines: 3,
          onPressed: () async {
            final yes = await showPencilConfirm(
              context,
              title: askTitle,
              message: ask,
              confirmLabel: Strings.picturesRemoveButton,
              cancelLabel: Strings.dialogCancel,
              loses: true,
            );
            if (yes) onRemove();
          },
        ),
    ],
  );
}
