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
    return SubPage(
      title: Strings.aboutTitle,
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.m),
        children: [
          // One taped lavender note, tucked in the back of the book; one
          // section per paragraph, split by a thin line.
          TextSections(
            paragraphs,
            index: 0,
            strongFirst: true,
            tint: PencilTint.lavender,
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
    );
  }
}
