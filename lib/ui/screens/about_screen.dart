// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../config.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../pencil/pencil.dart';
import '../routes.dart';
import '../widgets/sub_page.dart';
import 'thanks/link_block.dart';
import 'thanks/text_card.dart';

/// About: who made the app and what it is not, the picture notice, and the
/// links (source code, contact / report a picture, e-mail). Each link also shows
/// its address as selectable text, so it can be copied when no browser opens.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key, this.openUrl = openInBrowser});

  /// How a link opens.
  final OpenUrl openUrl;

  @override
  Widget build(BuildContext context) {
    return SubPage.slivers(
      title: Strings.aboutTitle,
      gagSpots: const [TextGags.doodle],
      slivers: [
        SliverList.list(
          children: [
            // Printed on the page: one section per paragraph, split by a
            // thin rule, with one standing doodle beside the first.
            TextSections(
              Strings.aboutParagraphs,
              strongFirst: true,
              doodle: PencilDoodleKind.letter,
            ),
            const SizedBox(height: AppSpacing.m),
            LinkBlock(
              label: Strings.aboutSource,
              url: AppConfig.sourceUrl,
              openUrl: openUrl,
            ),
            const SizedBox(height: AppSpacing.m),
            LinkBlock(
              label: AppConfig.catalogPictures
                  ? Strings.aboutReport
                  : Strings.aboutContact,
              url: AppConfig.reportUrl,
              openUrl: openUrl,
              index: 1,
            ),
            const SizedBox(height: AppSpacing.m),
            LinkBlock(
              label: Strings.aboutMail,
              url: '${AppConfig.contactMailUri()}',
              address: AppConfig.contactMail,
              openUrl: openUrl,
              index: 3,
            ),
            const SizedBox(height: AppSpacing.m),
            // The sponsors page: a thank-you, nothing is unlocked by it.
            if (AppConfig.sponsors) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: PencilButton(
                  maxLines: null,
                  primary: false,
                  index: 2,
                  label: Strings.sponsorsTitle,
                  onPressed: () =>
                      Navigator.of(context).pushNamed(AppRoutes.sponsors),
                ),
              ),
              const SizedBox(height: AppSpacing.m),
            ],
            // The licence page lists the packages and the two bundled fonts.
            Align(
              alignment: Alignment.centerLeft,
              child: PencilButton(
                maxLines: null,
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
