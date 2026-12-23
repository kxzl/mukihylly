// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../config.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../catalog_refresh_scope.dart';
import '../pencil/pencil.dart';
import '../widgets/sub_page.dart';
import 'thanks/link_block.dart';
import 'thanks/sponsor_name.dart';
import 'thanks/text_card.dart';

/// Thank you, sponsors: a warm short text, the names of the public sponsors as
/// plain text, and the link to become one. The names come from the list kept on
/// the phone (`CatalogRefresh.sponsors`), so the page works offline. It holds
/// no pictures from anywhere and makes no request of its own.
class SponsorsScreen extends StatelessWidget {
  const SponsorsScreen({super.key, this.openUrl = openInBrowser});

  /// How the sponsor link opens.
  final OpenUrl openUrl;

  @override
  Widget build(BuildContext context) {
    final names = CatalogRefreshScope.of(context).sponsors.names;
    final c = context.pencil.colors;
    final nameStyle = pencilLabelStyle(
      context,
      AppTextSizes.body,
      c.ink,
      weight: AppFontWeights.title,
    ).copyWith(height: 1.4);
    return SubPage.slivers(
      title: Strings.sponsorsTitle,
      gagSpots: const [TextGags.doodle],
      slivers: [
        SliverList.list(
          children: [
            TextSections(
              [
                AppConfig.catalogPictures
                    ? Strings.sponsorsIntro
                    : Strings.sponsorsIntroNoPictures,
                Strings.sponsorsUnlocks,
              ],
              strongFirst: true,
              doodle: PencilDoodleKind.cup,
            ),
            const SizedBox(height: AppSpacing.m),
            if (names.isEmpty)
              TextCard(Strings.sponsorsEmpty, strong: true)
            else ...[
              TextCard(Strings.sponsorsListHeading, strong: true),
              const SizedBox(height: AppSpacing.s),
            ],
          ],
        ),
        SliverList.builder(
          itemCount: names.length,
          itemBuilder: (context, i) => Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: SponsorName(name: names[i], style: nameStyle),
          ),
        ),
        SliverList.list(
          children: [
            if (names.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.s),
              Text(
                Strings.sponsorsPublicOnly,
                style: pencilLabelStyle(
                  context,
                  AppTextSizes.body,
                  c.inkSoft,
                  weight: AppFontWeights.body,
                ).copyWith(height: 1.4),
              ),
            ],
            const SizedBox(height: AppSpacing.m),
            LinkBlock(
              label: Strings.sponsorsBecome,
              url: AppConfig.sponsorUrl,
              openUrl: openUrl,
            ),
          ],
        ),
      ],
    );
  }
}
