import 'package:flutter/widgets.dart';

import '../data/catalog_images.dart';

/// Gives every screen the source of mug pictures. A widget that reads [maybeOf]
/// rebuilds only when the pack is opened or closed or the kill switch changes,
/// never while a download progresses.
class CatalogImagesScope extends InheritedNotifier<CatalogImages> {
  const CatalogImagesScope({
    super.key,
    required CatalogImages images,
    required super.child,
  }) : super(notifier: images);

  /// The pictures, or null when there is no scope above [context], which
  /// means every mug shows the placeholder.
  static CatalogImages? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<CatalogImagesScope>()
      ?.notifier;
}
