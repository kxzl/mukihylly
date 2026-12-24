// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/catalog_refresh.dart';
import '../../../data/download_failure.dart';
import '../../../data/image_pack_repository.dart';
import '../../../data/image_pack_state.dart';
import '../../../models/manifest.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../catalog_refresh_scope.dart';
import '../../pencil/pencil.dart';
import '../../widgets/download_block.dart';
import 'setting_text.dart';

/// A download on "Pictures and camera": its name over what it does.
class DownloadRow extends StatelessWidget {
  const DownloadRow({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // A node of its own: a screen reader reads the name, then what it does.
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Semantics(
          container: true,
          header: true,
          child: Text(title, style: settingTitle(context)),
        ),
      ),
      const SizedBox(height: AppSpacing.xs),
      child,
    ],
  );
}

/// In place of the button while the phone has no list of what there is to get:
/// "Try again" fetches it, and says why when that fails.
class ListMissing extends StatefulWidget {
  const ListMissing({super.key, required this.id, required this.state});

  /// Begins the key of the button.
  final String id;

  /// What the row says before anyone tapped.
  final String state;

  @override
  State<ListMissing> createState() => _ListMissingState();
}

class _ListMissingState extends State<ListMissing> {
  bool _tried = false;

  @override
  Widget build(BuildContext context) {
    final refresh = CatalogRefreshScope.of(context);
    final now = refresh.state;
    final running = now.phase == RefreshPhase.running;
    final failed = now.phase == RefreshPhase.failed;
    final line = running
        ? Strings.catalogChecking
        : !_tried
        ? widget.state
        : !failed
        ? Strings.quickScanUnavailable
        : switch (now.failure) {
            DownloadFailure.offline => Strings.scanOffline,
            DownloadFailure.noSpace => Strings.scanNoSpace,
            _ => now.error ?? Strings.scanFailed,
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          container: true,
          liveRegion: _tried,
          child: Text(
            line,
            style: _tried && failed
                ? settingError(context)
                : settingState(context),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        PencilButton(
          key: ValueKey('${widget.id}-list'),
          label: Strings.scanRetry,
          primary: false,
          maxLines: 3,
          onPressed: running
              ? null
              : () {
                  setState(() => _tried = true);
                  refresh.checkNow();
                },
        ),
      ],
    );
  }
}

/// The words of one pack on "Pictures and camera".
class PackWords {
  const PackWords({
    required this.title,
    required this.why,
    required this.newOnes,
    required this.done,
    required this.get,
    required this.getNoSize,
    required this.getNew,
    required this.getNewNoSize,
    required this.missing,
  });

  final String title;
  final String why;
  final String newOnes;
  final String done;
  final String Function(String size) get;
  final String getNoSize;
  final String Function(String size) getNew;
  final String getNewNoSize;

  /// What it says while there is no list of downloads.
  final String missing;
}

/// The row of a downloadable pack: one tap gets it, or what is new of it.
/// Removing is on "Make room on the phone". [view] is what [pack] shows,
/// [entry] what the manifest offers.
class PackDownloadRow extends StatelessWidget {
  const PackDownloadRow({
    super.key,
    required this.id,
    required this.pack,
    required this.view,
    required this.entry,
    required this.words,
    this.primary = false,
  });

  final String id;
  final ImagePackRepository pack;
  final PackView view;
  final ManifestFile? entry;
  final PackWords words;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final state = pack.value;
    final bytes = entry?.bytes;
    final size = bytes == null ? null : Strings.fileSize(bytes);
    final update = view == PackView.updateAvailable;
    final offered = entry != null && (view == PackView.notDownloaded || update);
    final Widget child;
    if (view == PackView.notDownloaded && entry == null) {
      child = ListMissing(id: id, state: words.missing);
    } else if (view == PackView.switchedOff) {
      child = Text(Strings.picturesSwitchedOff, style: settingState(context));
    } else {
      child = DownloadBlock(
        id: id,
        downloading: view == PackView.downloading,
        percent: state.percent,
        onStop: pack.cancel,
        line: update ? words.newOnes : words.why,
        problem: downloadProblem(state.failure) ?? state.error,
        done: view == PackView.downloaded ? words.done : null,
        get: !offered
            ? null
            : update
            ? (size == null ? words.getNewNoSize : words.getNew(size))
            : (size == null ? words.getNoSize : words.get(size)),
        bytes: bytes,
        onGet: pack.download,
        primary: primary,
      );
    }
    return DownloadRow(title: words.title, child: child);
  }
}
