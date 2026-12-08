// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../widgets/sub_page.dart';

/// About: who made the app and what it is not.
// TODO(design): the text is generic. The final text must name the rights
// holders as in docs/research/support-reviews-disclosure.md (README "Not
// decided" 8).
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
          Text(Strings.aboutText1, style: text.bodyLarge),
          const SizedBox(height: AppSpacing.m),
          Text(Strings.aboutText2, style: text.bodyLarge),
        ],
      ),
    );
  }
}
