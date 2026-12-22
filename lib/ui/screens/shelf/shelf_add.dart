// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../routes.dart';
import '../../widgets/add_mug.dart';
import '../home_screen.dart';
import '../scan_screen.dart';

/// What the ghost mug and "Add a mug" do: open the choice of the camera or
/// the list. On a phone that cannot scan (no recognition model) there is no
/// camera to offer, so it goes straight to the list, the Find page.
void openAddChoice(BuildContext context) {
  void toList() => Navigator.of(context).pushNamed(AppRoutes.find);

  if (!canScan(context)) return toList();
  showAddMugChoice(
    context,
    onCamera: () => ScanScreen.open(context),
    onList: toList,
  );
}
