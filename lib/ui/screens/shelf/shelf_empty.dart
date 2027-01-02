// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../book/book.dart';
import '../../pencil/pencil.dart';
import '../../icons/pencil_icons.dart';
import '../../ui_scale.dart';
import '../../widgets/add_mug.dart';
import '../../widgets/ghost_mug.dart';
import '../../widgets/pet_critter.dart';
import '../../widgets/pictures_offer.dart';
import '../settings/backup_actions.dart';

/// The shelf with no mug on it: a heading, the two ways to add the first mug
/// (and, below them, bringing a saved copy back),
/// and one step with a sleeping cat and dog on it (the page's one doodle) and
/// the ghost mug between them, the only mug on the shelf.
class ShelfEmpty extends StatelessWidget {
  const ShelfEmpty({super.key, required this.host});

  /// The page this stands on. Bringing a copy back fills the shelf and takes
  /// this widget away, so the message and Undo after it need a context that
  /// stays.
  final BuildContext host;

  /// The step is this wide at most, and the buttons are as wide.
  static const double _stepWidth = 312;

  /// The ghost mug's cell: as wide as it is high.
  static const double _ghostSize = 96;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    // On a phone on its side the two ways in stand side by side, so that
    // both are whole above the tabs.
    final beside =
        BookTokens.isLow(MediaQuery.sizeOf(context)) &&
        !UiScale.isRoomy(context);
    final camera = PencilButton(
      key: const ValueKey('empty-camera'),
      glyph: PencilGlyph.camera,
      label: Strings.addCameraTitle,
      maxLines: 3,
      onPressed: () => openCamera(context),
    );
    final byName = PencilButton(
      key: const ValueKey('empty-name'),
      glyph: PencilGlyph.search,
      label: Strings.addListTitle,
      maxLines: 3,
      primary: false,
      index: 1,
      onPressed: () => openFindByName(context),
    );
    return Padding(
      padding: beside
          ? const EdgeInsets.fromLTRB(
              AppSpacing.l,
              AppSpacing.s,
              AppSpacing.l,
              AppSpacing.l,
            )
          : const EdgeInsets.all(AppSpacing.l),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.m,
        children: [
          Semantics(
            header: true,
            child: Text(
              Strings.addFirstTitle,
              style: pencilLabelStyle(
                context,
                AppTextSizes.title,
                c.ink,
                weight: AppFontWeights.title,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          // One child, so an offer with nothing to say leaves no gap.
          Column(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: beside ? 2 * _stepWidth : _stepWidth,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.sm,
                  children: [
                    if (beside)
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: AppSpacing.sm,
                          children: [
                            Expanded(child: camera),
                            Expanded(child: byName),
                          ],
                        ),
                      )
                    else ...[
                      camera,
                      byName,
                    ],
                    // For a new or wiped phone. White and last: most people
                    // here have no copy.
                    PencilButton(
                      key: const ValueKey('empty-bring-back'),
                      label: Strings.importTitle,
                      maxLines: 3,
                      primary: false,
                      index: 2,
                      onPressed: () => importBackup(host),
                    ),
                  ],
                ),
              ),
              const PicturesOffer.emptyShelf(),
            ],
          ),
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
        ],
      ),
    );
  }
}
