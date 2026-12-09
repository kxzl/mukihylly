// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../routes.dart';

/// A screen with a pencil sticker back button and a hanging sign title:
/// everything but Home. The page is paper with the faint grain; the body sits
/// under the sign. The title wraps at word breaks, so a long one or a large
/// text size grows the sign and never clips it.
class SubPage extends StatelessWidget {
  const SubPage({super.key, required this.title, required this.body});

  final String title;
  final Widget body;

  /// The room the back button takes on the left, and the same on the right so
  /// the sign stays centred.
  static const double _side = AppSizes.tap + AppSpacing.sm;

  /// The sub-page sign is the small one: the smallest size that still has the
  /// word-by-word tilt, on a short string, so it takes about 68 dp, not 88.
  static const double _signSize = PencilTokens.handJitterFrom;
  static const double _signString = 12;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PaperPage(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.sm,
                      AppSpacing.s,
                      0,
                      0,
                    ),
                    child: Tooltip(
                      message: Strings.back,
                      excludeFromSemantics: true,
                      child: PencilStickerButton(
                        glyph: PencilGlyph.back,
                        label: Strings.back,
                        onPressed: () => AppRoutes.back(context),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: PencilSignTitle(
                        title,
                        size: _signSize,
                        stringLength: _signString,
                      ),
                    ),
                  ),
                  const SizedBox(width: _side),
                ],
              ),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}
