// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../pencil/pencil.dart';
import '../support_scope.dart';
import '../widgets/sub_page.dart';
import 'thanks/text_card.dart';
import 'thanks/wrap_button.dart';

/// Opens [url] outside the app. Tests pass their own.
typedef OpenUrl = Future<void> Function(Uri url);

Future<void> _openInBrowser(Uri url) async {
  await launchUrl(url, mode: LaunchMode.externalApplication);
}

/// About: who made the app and what it is not, the picture notice, and the
/// two links (source code, contact / report a picture). Each link also shows
/// its address as selectable text, so it can be copied when no browser opens.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key, this.openUrl = _openInBrowser});

  /// How a link opens.
  final OpenUrl openUrl;

  @override
  Widget build(BuildContext context) {
    final paragraphs = Strings.aboutParagraphsFor(
      tips: SupportScope.tipsOn(context),
    );
    return SubPage.slivers(
      title: Strings.aboutTitle,
      gagSpots: const [TextGags.doodle],
      slivers: [
        SliverList.list(
          children: [
            // Printed on the page: one section per paragraph, split by a
            // thin rule, with one standing doodle beside the first.
            TextSections(
              paragraphs,
              strongFirst: true,
              doodle: PencilDoodleKind.letter,
            ),
            const SizedBox(height: AppSpacing.m),
            _LinkBlock(
              label: Strings.aboutSource,
              url: AppConfig.sourceUrl,
              openUrl: openUrl,
            ),
            const SizedBox(height: AppSpacing.m),
            _LinkBlock(
              label: Strings.aboutReport,
              url: AppConfig.reportUrl,
              openUrl: openUrl,
              index: 1,
            ),
            const SizedBox(height: AppSpacing.m),
            // The licence page lists the packages and the two bundled fonts.
            Align(
              alignment: Alignment.centerLeft,
              child: WrapButton(
                primary: false,
                label: Strings.aboutLicenses,
                onPressed: () => showLicensePage(
                  context: context,
                  applicationName: Strings.appName,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A link: a button with the label, and the address under it as selectable
/// text.
class _LinkBlock extends StatelessWidget {
  const _LinkBlock({
    required this.label,
    required this.url,
    required this.openUrl,
    this.index = 0,
  });

  final String label;
  final String url;
  final OpenUrl openUrl;
  final int index;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WrapButton(
          primary: false,
          index: index,
          label: label,
          onPressed: () => openUrl(Uri.parse(url)),
        ),
        const SizedBox(height: AppSpacing.xs),
        SelectableText(
          url,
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
