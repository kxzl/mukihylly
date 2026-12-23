// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../pencil/pencil.dart';

/// The frame of a scene thumbnail: [child] cut out as a kit photo plate
/// (scissor edge, pencil line, its own sliver; a hard-edged clip, no
/// shadow). [index] seeds the cut.
class SceneThumbFrame extends StatelessWidget {
  const SceneThumbFrame({super.key, required this.child, this.index = 0});

  static const double width = 56;
  static const double height = 40;

  final Widget child;
  final int index;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: PencilPhotoPlate(index: index, child: child),
    );
  }
}
