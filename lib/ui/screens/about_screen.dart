// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../pencil/pencil.dart';
import '../widgets/sub_page.dart';
import 'thanks/text_card.dart';
import 'thanks/wrap_button.dart';

/// About: who made the app and what it is not.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final paragraphs = Strings.aboutParagraphs;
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
