// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../book/book.dart';
import '../../icons/pencil_icons.dart';
import '../../pencil/pencil.dart';
import '../../routes.dart';
import '../home_screen.dart';
import 'book_seams.dart';

/// The shelf with no mug on it: one empty step with a sleepy critter on it
/// (the page's one doodle), a warm line printed on the page, the way to the
/// mugs the user does not own yet and a printed arrow down to its tab.
// TODO(design): README "Not decided" 5 and 6 ask for a quick "I own it" place
// too.
class ShelfEmpty extends StatelessWidget {
  const ShelfEmpty({super.key});

  /// The step is this wide at most, and the message wraps in
  /// [_messageWidth].
  static const double _stepWidth = 200;
  static const double _messageWidth = 260;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.l),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.m,
        children: [
          StandUp(
            depth: BookDepth.floor,
            child: SizedBox(
              width: _stepWidth,
              height: PencilTokens.sleepyMugSize.height + 24,
              child: const Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: ShelfStep(),
                  ),
                  Positioned(
                    bottom: PencilTokens.plankHeight - 4,
                    child: ShelfCritter(ShelfCritterKind.catSleeping),
                  ),
                ],
              ),
            ),
          ),
          // Printed on the page: no card, so it cannot be taken for a button.
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _messageWidth),
            child: Text(
              Strings.emptyShelfTitle,
              style: pencilLabelStyle(
                context,
                AppTextSizes.field,
                c.ink,
                weight: AppFontWeights.body,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          PencilButton(
            label: Strings.emptyShelfButton,
            onPressed: () {
              final tabs = HomeTabs.maybeOf(context);
              tabs == null
                  ? AppRoutes.switchHome(context, AppRoutes.missing)
                  : tabs.select(HomeTab.missing);
            },
          ),
          // A printed arrow towards the Not yet owned tab at the foot.
          ExcludeSemantics(
            child: RotatedBox(
              quarterTurns: 1,
              child: PencilIcon(PencilGlyph.forward, size: 28, ink: c.ink),
            ),
          ),
        ],
      ),
    );
  }
}
