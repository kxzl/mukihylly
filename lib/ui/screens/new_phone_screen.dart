// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../pencil/pencil.dart';
import '../widgets/sub_page.dart';
import 'thanks/text_card.dart';

/// "Getting a new phone?": five steps to bring the collection along, and a
/// line for a switch between Android and iPhone.
class NewPhoneScreen extends StatelessWidget {
  const NewPhoneScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final steps = [
      Strings.newPhoneStep1,
      Strings.newPhoneStep2,
      Strings.newPhoneStep3,
      Strings.newPhoneStep4,
      Strings.newPhoneStep5,
    ];
    return SubPage.slivers(
      title: Strings.newPhoneTitle,
      gagSpots: const [TextGags.doodle],
      slivers: [
        SliverList.list(
          children: [
            TextSections(
              [
                Strings.newPhoneHeading,
                for (var i = 0; i < steps.length; i++) '${i + 1}. ${steps[i]}',
                Strings.newPhoneSwitch,
              ],
              strongFirst: true,
              doodle: PencilDoodleKind.box,
            ),
          ],
        ),
      ],
    );
  }
}
