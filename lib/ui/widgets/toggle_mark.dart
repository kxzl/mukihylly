// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../logic/easter_eggs.dart';
import '../../models/collection_entry.dart';
import '../../strings.dart';
import '../collection_scope.dart';
import '../motion/flipbook_flick.dart';
import '../motion/sticky_note_toast.dart';

/// Sets [mark] on the mug, or removes it if the mug already has that mark, and
/// pins a sticky note when a mark was set. Use it in a gesture callback.
void toggleMark(BuildContext context, String mugId, Mark mark) {
  final store = CollectionScope.storeOf(context);
  store.toggle(mugId, mark);
  switch (store.value.markOf(mugId)) {
    case Mark.owned:
      // A round number of owned mugs gets a rubber stamp on the slip, once.
      // Only this mark action can stamp (never an import or a restore), and
      // the highest stamped milestone is kept in the settings.
      final int? due = stampDue(
        store.value.ownedCount,
        store.value.settings.stampedMilestone,
      );
      if (due != null) {
        store.updateSettings((s) => s.copyWith(stampedMilestone: due));
        // The page riffles once as the stamp shows.
        FlipbookFlick.play(context);
      }
      StickyNoteToast.show(
        context,
        message: Strings.toastOwned,
        tint: StickyTint.spruce,
        stamp: due == null ? null : Strings.stampNumber(due),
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
