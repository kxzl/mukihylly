// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../widgets/coming_later.dart';
import '../widgets/sub_page.dart';

/// Say thanks: the text and three tip buttons. Tips come later.
class ThanksScreen extends StatelessWidget {
  const ThanksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SubPage(
      title: Strings.thanksTitle,
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.m),
        children: [
          Text(Strings.thanksText1, style: text.bodyLarge),
          const SizedBox(height: AppSpacing.m),
          Text(Strings.thanksText2, style: text.bodyLarge),
          const SizedBox(height: AppSpacing.l),
          for (final tip in const [
            Strings.tipSmall,
            Strings.tipMedium,
            Strings.tipBig,
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s),
              child: FilledButton(
                onPressed: () => showComingLater(context),
                child: Text(tip),
              ),
            ),
        ],
      ),
    );
  }
}
