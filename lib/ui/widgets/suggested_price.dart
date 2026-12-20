// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../models/mug.dart';
import '../../strings.dart';
import '../catalog_scope.dart';
import '../collection_scope.dart';
import '../screens/overview/overview_stats.dart';

/// "Suggested price: €30 to €40" for a scanned mug: the catalog's rough value
/// in the display currency. Draws nothing when the catalog has no value for
/// the mug.
class SuggestedPrice extends StatelessWidget {
  const SuggestedPrice({
    super.key,
    required this.mug,
    this.style,
    this.textAlign,
  });

  final Mug mug;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final guide = mugGuideText(
      mug,
      CollectionScope.of(context).settings.currency,
      CatalogScope.ratesOf(context),
    );
    if (guide == null) return const SizedBox.shrink();
    return Text(Strings.scanPrice(guide), textAlign: textAlign, style: style);
  }
}
