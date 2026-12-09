// The pop-up kit pieces of the `#/book` gallery: a design tool of the web
// preview, never part of the app. Package B2 owns this file from A1 on and
// fills it with its pieces (die-cut mugs, steps, tab chips, pull-tabs,
// critters, prints). Its sample words are test text, not UI strings.
import 'package:flutter/widgets.dart';

/// The kit pieces, as slivers for the floor of a gallery page. A1: empty.
class PopupGallery extends StatelessWidget {
  const PopupGallery({super.key});

  @override
  Widget build(BuildContext context) =>
      const SliverToBoxAdapter(child: SizedBox.shrink());
}
