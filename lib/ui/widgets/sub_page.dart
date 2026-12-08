// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../icons/pencil_icons.dart';
import '../routes.dart';
import 'sticker_button.dart';

/// A screen with a sticker back button and a title: everything but Home.
class SubPage extends StatelessWidget {
  const SubPage({super.key, required this.title, required this.body});

  final String title;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: StickerButton(
          pencil: PencilGlyph.back,
          label: Strings.back,
          onPressed: () => AppRoutes.back(context),
        ),
        title: Text(title),
      ),
      body: SafeArea(child: body),
    );
  }
}
