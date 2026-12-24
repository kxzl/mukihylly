// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../theme/app_theme.dart';
import '../../pencil/pencil.dart';

/// Opens [url] outside the app. Tests pass their own.
typedef OpenUrl = Future<void> Function(Uri url);

/// The default [OpenUrl]: the phone's browser.
Future<void> openInBrowser(Uri url) async {
  await launchUrl(url, mode: LaunchMode.externalApplication);
}

/// A link: a button with the label, and the address under it as selectable
/// text, so it can be copied when no browser opens.
class LinkBlock extends StatelessWidget {
  const LinkBlock({
    super.key,
    required this.label,
    required this.url,
    required this.openUrl,
    this.index = 0,
    this.address,
  });

  final String label;
  final String url;
  final OpenUrl openUrl;

  /// The address shown under the button, when it is not [url] itself.
  final String? address;

  /// The place among its neighbours: seeds the cut of the button.
  final int index;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PencilButton(
          maxLines: null,
          primary: false,
          index: index,
          label: label,
          onPressed: () => openUrl(Uri.parse(url)),
        ),
        const SizedBox(height: AppSpacing.xs),
        SelectableText(
          address ?? url,
          style: pencilLabelStyle(
            context,
            AppTextSizes.body,
            c.inkSoft,
            weight: AppFontWeights.body,
          ),
        ),
      ],
    );
  }
}
