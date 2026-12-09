// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../motion/pop_up.dart';
import '../../pencil/pencil.dart';
import '../../routes.dart';
import '../home_screen.dart';

/// The shelf with no mug on it: an empty plank with one sleepy paper mug, a
/// warm line on a paper card and a way to the mugs the user does not own yet.
// TODO(design): README "Not decided" 5 and 6 ask for a quick "I own it" place
// too.
class ShelfEmpty extends StatelessWidget {
  const ShelfEmpty({super.key});

  /// The mug card on the plank.
  static const double _card = 112;

  /// The room over the card for the steam doodle.
  static final double _steam = PencilTokens.steamSize.height;
  static final double _steamWidth = PencilTokens.steamSize.width;

  /// The message card is this wide at most, so a sentence wraps in it.
  static const double _messageWidth = 260;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    const card = _card;
    return PopUpScope(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.l),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.m,
            children: [
              PopUp(
                child: SizedBox(
                  width: card + 2 * AppSpacing.xl,
                  height: _steam + card + PencilTokens.plankHeight - 4,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: _steam + card - 4,
                        child: const PencilPlank(),
                      ),
                      // The one doodle: a curl of steam in the empty air over
                      // the mug card, clear of the text and the buttons.
                      Positioned(
                        top: 0,
                        left: AppSpacing.xl + (card - _steamWidth) / 2,
                        child: const PencilDoodle.steam(),
                      ),
                      Positioned(
                        top: _steam,
                        left: AppSpacing.xl,
                        child: SizedBox.square(
                          dimension: card,
                          child: PencilCard(
                            index: 1,
                            carriesText: false,
                            padding: const EdgeInsets.all(8),
                            child: ExcludeSemantics(
                              child: PencilMug(
                                color: c.lavender,
                                shape: PencilMugShape.belly,
                                pattern: PencilMugPattern.plain,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // A card, not a pill: narrow and roomy, so the text wraps on
              // paper and cannot be taken for a button.
              PopUp(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _messageWidth),
                  child: PencilCard(
                    index: 2,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.l,
                      vertical: AppSpacing.m,
                    ),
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
                ),
              ),
              PopUp(
                child: PencilButton(
                  label: Strings.emptyShelfButton,
                  onPressed: () {
                    final tabs = HomeTabs.maybeOf(context);
                    tabs == null
                        ? AppRoutes.switchHome(context, AppRoutes.missing)
                        : tabs.select(HomeTab.missing);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
