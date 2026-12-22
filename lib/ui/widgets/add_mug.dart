// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../recognition_scope.dart';
import '../catalog_refresh_scope.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../recognition_files_scope.dart';
import '../routes.dart';
import '../screens/home_screen.dart' show canScan;
import '../screens/scan_screen.dart';
import '../screens/scanner_page.dart';
import '../ui_scale.dart';

/// The one way to add a mug: a note flap with two big buttons, the camera and
/// the name, the same whether the scanner is on the phone or not. Opened by
/// the ghost mug of the shelf.
Future<void> openAddChoice(BuildContext context) async {
  final camera = await showPencilDialog<bool>(
    context,
    builder: (_) => _AddChoice(cameraLine: _cameraLine(context)),
  );
  if (camera == null || !context.mounted) return;
  camera ? await openCamera(context) : await openFindByName(context);
}

/// The camera: the scan screen, or first the page that gets what it needs.
Future<void> openCamera(BuildContext context) {
  if (canScan(context)) return ScanScreen.open(context);
  return Navigator.of(context).push<void>(
    AppRoutes.pageRoute(
      const RouteSettings(name: AppRoutes.scanner),
      ScannerPage(
        fromFind: ModalRoute.of(context)?.settings.name == AppRoutes.find,
      ),
    ),
  );
}

/// Find a mug: the search over the whole catalog, where a mug is found by its
/// name. Back returns to where the user was.
Future<void> openFindByName(BuildContext context) =>
    Navigator.of(context).pushNamed(AppRoutes.find);

/// The line under the camera: what it needs first, when it needs something.
String _cameraLine(BuildContext context) {
  if (RecognitionScope.maybeOf(context) != null) return Strings.addCameraLine;
  final files = RecognitionFilesScope.of(context);
  if (files.value.installed) return Strings.addCameraLine;
  return Strings.addCameraNeeds(
    Strings.megabytes(
      scannerDownloadBytes(
        files.value,
        CatalogRefreshScope.of(context).manifest,
      ),
    ),
  );
}

class _AddChoice extends StatelessWidget {
  const _AddChoice({required this.cameraLine});

  final String cameraLine;

  @override
  Widget build(BuildContext context) => PencilNoteDialog(
    title: Strings.addChoiceTitle,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        _Door(
          key: const ValueKey('add-camera'),
          glyph: PencilGlyph.camera,
          title: Strings.addCameraTitle,
          line: cameraLine,
          onTap: () => Navigator.of(context).pop(true),
        ),
        _Door(
          key: const ValueKey('add-list'),
          glyph: PencilGlyph.search,
          title: Strings.addListTitle,
          line: Strings.addListLine,
          index: 1,
          onTap: () => Navigator.of(context).pop(false),
        ),
      ],
    ),
    actions: [
      PencilButton(
        label: Strings.dialogCancel,
        primary: false,
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
  );
}

/// One of the two big buttons of the Add choice: an icon, a title and a line.
class _Door extends StatelessWidget {
  const _Door({
    super.key,
    required this.glyph,
    required this.title,
    required this.line,
    required this.onTap,
    this.index = 0,
  });

  final PencilGlyph glyph;
  final String title;
  final String line;
  final VoidCallback onTap;
  final int index;

  @override
  Widget build(BuildContext context) {
    final ink = context.pencil.colors.ink;
    final spoken = '$title. $line';
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: pencilLabelStyle(
            context,
            AppTextSizes.button,
            ink,
            weight: AppFontWeights.body,
          ),
        ),
        Text(
          line,
          style: pencilLabelStyle(
            context,
            AppTextSizes.bodyLarge,
            ink,
            weight: FontWeight.w600,
          ),
        ),
      ],
    );
    final Widget icon = PencilIcon(glyph, size: AppIconSizes.large);
    // With large text the words take the whole width: the icon goes above
    // them, and at the largest sizes it goes, so both choices stay in view.
    final large = UiScale.textFactorOf(context) >= BookTokens.largeTextScale;
    return PencilCard(
      index: index + 1,
      onTap: onTap,
      semanticLabel: spoken,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.sm,
      ),
      child: ExcludeSemantics(
        child: large
            ? words
            : UiScale.isRoomy(context)
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: icon,
                  ),
                  words,
                ],
              )
            : Row(
                spacing: AppSpacing.m,
                children: [
                  icon,
                  Expanded(child: words),
                ],
              ),
      ),
    );
  }
}
