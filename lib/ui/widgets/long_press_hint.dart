// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../collection_scope.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';

/// A quiet line that says a mug can be pressed and held for quick actions. A
/// list shows it the first [maxViews] times the user sees a mug list (the count
/// is in the settings), then it is gone. Whether it shows is decided once, when
/// the list appears, so it does not blink out during the visit that counted it.
/// It is printed flat on the page: no card.
class LongPressHint extends StatefulWidget {
  const LongPressHint({super.key});

  /// How many list views show the hint.
  static const int maxViews = 3;

  @override
  State<LongPressHint> createState() => _LongPressHintState();
}

class _LongPressHintState extends State<LongPressHint> {
  late final bool _show =
      CollectionScope.storeOf(context).value.settings.longPressHintViews <
      LongPressHint.maxViews;

  @override
  void initState() {
    super.initState();
    if (!_show) return;
    // After the first frame, so the settings change never lands mid-build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      CollectionScope.storeOf(context).updateSettings(
        (s) => s.copyWith(longPressHintViews: s.longPressHintViews + 1),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    final ink = context.pencil.colors.ink;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.m,
        0,
        AppSpacing.m,
        AppSpacing.xs,
      ),
      child: Row(
        spacing: AppSpacing.xs,
        children: [
          PencilIcon(PencilGlyph.touch, size: AppIconSizes.small, ink: ink),
          Flexible(
            child: Text(
              Strings.longPressHint,
              style: pencilLabelStyle(
                context,
                AppTextSizes.tag,
                ink,
                weight: AppFontWeights.body,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
