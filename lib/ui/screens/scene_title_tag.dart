// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../pencil/pencil.dart';

/// A section title for a page that stands on the scene: the words sit on a
/// small non-hanging [PencilTag], so no text stands straight on the washed
/// backdrop (round 4, decision K). It stands in until the kit's
/// `PencilSectionTitle(onScene: true)` lands, then this is replaced by it.
/// Set [first] for the first thing on a page (no room above).
class SceneTitleTag extends StatelessWidget {
  const SceneTitleTag(
    this.text, {
    super.key,
    this.first = false,
    this.index = 0,
  });

  final String text;
  final bool first;

  /// Seeds the cut of the tag.
  final int index;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(
      top: first ? 0 : AppSpacing.sectionAbove,
      bottom: AppSpacing.sectionBelow,
    ),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: Semantics(
        header: true,
        child: PencilTag(
          label: text,
          index: index,
          hanging: false,
          // Wraps instead of running off the page at large text.
          maxLines: 2,
        ),
      ),
    ),
  );
}
