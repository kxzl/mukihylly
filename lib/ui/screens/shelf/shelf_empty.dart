// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../motion/pop_up.dart';
import '../../routes.dart';
import '../../widgets/mug_image.dart';

/// The shelf with no mug on it: a sleepy mug, a warm line and a way to the
/// mugs the user does not own yet.
// TODO(design): the sleepy mug doodle on one plank (README "Not decided" 5 and
// 6 ask for a quick "I own it" place too). Until the art exists this is the
// flat placeholder mug.
class ShelfEmpty extends StatelessWidget {
  const ShelfEmpty({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return PopUpScope(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.l),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.m,
            children: [
              const PopUp(child: MugImage(image: null, size: 96)),
              PopUp(
                child: Text(
                  Strings.emptyShelfTitle,
                  style: text.titleMedium,
                  textAlign: TextAlign.center,
                ),
              ),
              PopUp(
                child: FilledButton(
                  onPressed: () =>
                      AppRoutes.switchHome(context, AppRoutes.missing),
                  child: const Text(Strings.emptyShelfButton),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
