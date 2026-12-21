// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../book/book.dart';
import '../../pencil/pencil.dart';
import '../../routes.dart';
import '../../widgets/ghost_mug.dart';
import '../../widgets/pet_critter.dart';
import '../home_screen.dart';
import 'shelf_add.dart';

/// The shelf with no mug on it: one step with a sleeping cat and dog on it
/// (the page's one doodle) and the ghost mug between them, the only mug on
/// the shelf, a warm line printed on the page that points to it, and the way
/// to the mugs the user does not own yet.
// TODO(design): README "Not decided" 5 and 6 ask for a quick "I own it" place
// too.
class ShelfEmpty extends StatelessWidget {
  const ShelfEmpty({super.key});

  /// The step is this wide at most, and the message wraps in
  /// [_messageWidth].
  static const double _stepWidth = 312;

  /// The ghost mug's cell: as wide as it is high.
  static const double _ghostSize = 96;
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
              height: _ghostSize + HomeBookTokens.stepFoot + 4,
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  const Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: PencilPlank(step: true),
                  ),
                  // The ghost mug stands between the cat and the dog: the only
                  // mug on the shelf, and the way to add the first. Its cell
                  // keeps room for a shadow under the foot, so it starts lower.
                  Positioned(
                    bottom:
                        HomeBookTokens.stepFoot + 4 - PencilPopUp.mugSlotRoom,
                    width: _ghostSize,
                    child: GhostMug(
                      size: _ghostSize,
                      onTap: () => openAddChoice(context),
                    ),
                  ),
                  // The cat and the dog share the step; a tap wakes either.
                  Positioned(
                    left: 4,
                    bottom: HomeBookTokens.stepFoot + 4,
                    child: PetCritter(
                      PencilCritterKind.catSleeping,
                      label: Strings.petCatLabel,
                    ),
                  ),
                  Positioned(
                    right: 4,
                    bottom: HomeBookTokens.stepFoot + 4,
                    child: PetCritter(
                      PencilCritterKind.dogSleeping,
                      label: Strings.petDogLabel,
                    ),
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
        ],
      ),
    );
  }
}
