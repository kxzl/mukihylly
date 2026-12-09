// The pop-up kit pieces of the `#/book` gallery: a design tool of the web
// preview, never part of the app. Its sample words are test text, not UI
// strings.
import 'package:flutter/widgets.dart';

import 'popup_kit_gallery.dart';

/// The kit pieces, as slivers for the floor of a gallery page: die-cut mugs
/// on V-fold steps, photo prints, tab chips, pull-tabs, slips, critters and
/// frame trees ([PopupKitSections], [PopupKitSections2]).
class PopupGallery extends StatelessWidget {
  const PopupGallery({super.key});

  @override
  Widget build(BuildContext context) => const SliverList(
    delegate: SliverChildListDelegate.fixed([
      PopupKitSections(),
      PopupKitSections2(),
    ]),
  );
}
