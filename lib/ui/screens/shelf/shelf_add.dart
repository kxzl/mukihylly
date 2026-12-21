// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../routes.dart';
import '../../widgets/add_mug.dart';
import '../home_screen.dart';
import '../scan_screen.dart';

/// What the ghost mug of the shelf does: opens the choice of the camera or
/// the list. On a phone that cannot scan (no recognition model) there is no
/// camera to offer, so it goes straight to the list of mugs not yet owned.
void openAddChoice(BuildContext context) {
  void toList() {
    final tabs = HomeTabs.maybeOf(context);
    tabs == null
        ? AppRoutes.switchHome(context, AppRoutes.missing)
        : tabs.select(HomeTab.missing);
  }

  if (!canScan(context)) return toList();
  showAddMugChoice(
    context,
    onCamera: () => ScanScreen.open(context),
    onList: toList,
  );
}
