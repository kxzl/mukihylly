// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../pencil/pencil.dart';
import '../widgets/sub_page.dart';
import 'settings/backup_actions.dart';
import 'settings/printed_panel.dart';
import 'settings/setting_text.dart';

/// Moving to a new phone: three steps, with the button for each phone in its
/// step.
class NewPhoneScreen extends StatelessWidget {
  const NewPhoneScreen({super.key});

  @override
  Widget build(BuildContext context) {
    String line(int number, String text) => '$number. $text';
    Widget step(int number, String text, [Widget? button]) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(line(number, text), style: settingTitle(context)),
        if (button != null) ...[const SizedBox(height: AppSpacing.sm), button],
      ],
    );
    final rows = [
      step(
        1,
        Strings.newPhoneStep1,
        PencilButton(
          label: Strings.newPhoneSend,
          // Never cut: three lines at the largest text.
          maxLines: 3,
          onPressed: () => exportBackup(context),
        ),
      ),
      step(2, Strings.newPhoneStep2),
      step(
        3,
        Strings.newPhoneStep3,
        PencilButton(
          label: Strings.newPhoneGet,
          // Never cut: three lines at the largest text.
          maxLines: 3,
          index: 1,
          onPressed: () => importBackup(context),
        ),
      ),
      Text(Strings.newPhoneKeep, style: settingState(context)),
    ];
    return SubPage.slivers(
      title: Strings.newPhoneTitle,
      slivers: [
        SliverList.separated(
          itemCount: rows.length,
          itemBuilder: (context, index) => rows[index],
          separatorBuilder: (context, index) => const PrintedRule(),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.l)),
      ],
    );
  }
}
