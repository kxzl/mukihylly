// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../models/collection_entry.dart';
import '../../strings.dart';
import '../collection_scope.dart';
import '../motion/sticky_note_toast.dart';

/// Sets [mark] on the mug, or removes it if the mug already has that mark, and
/// pins a sticky note when a mark was set. Use it in a gesture callback.
void toggleMark(BuildContext context, String mugId, Mark mark) {
  final store = CollectionScope.storeOf(context);
  store.toggle(mugId, mark);
  switch (store.value.markOf(mugId)) {
    case Mark.owned:
      StickyNoteToast.show(
        context,
        message: Strings.toastOwned,
        tint: StickyTint.spruce,
      );
    case Mark.wishlist:
      StickyNoteToast.show(
        context,
        message: Strings.toastWishlist,
        tint: StickyTint.heart,
      );
    case null:
      break;
  }
}
