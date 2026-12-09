// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../widgets/sub_page.dart';

/// About: who made the app and what it is not.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SubPage(
      title: Strings.aboutTitle,
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.m),
        children: [
          for (final paragraph in Strings.aboutParagraphs) ...[
            Text(paragraph, style: text.bodyLarge),
            const SizedBox(height: AppSpacing.m),
          ],
          // The licence page lists the packages and the two bundled fonts.
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: () => showLicensePage(
                context: context,
                applicationName: Strings.appName,
              ),
              child: Text(Strings.aboutLicenses),
            ),
          ),
        ],
      ),
    );
  }
}
