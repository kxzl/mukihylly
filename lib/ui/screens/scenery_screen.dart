import 'package:flutter/widgets.dart';

import '../../strings.dart';
import '../widgets/coming_later.dart';
import '../widgets/sub_page.dart';

/// Settings, Scenery: which picture sits at the top of the shelf.
// TODO(design): the scene list and style choice come with the scenery task.
class SceneryScreen extends StatelessWidget {
  const SceneryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SubPage(
      title: Strings.sceneryTitle,
      body: ComingLaterBody(intro: Strings.sceneryIntro),
    );
  }
}
