// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../models/collection_entry.dart';
import '../../models/mug.dart';
import '../../strings.dart';
import '../../theme/app_motion.dart';
import '../collection_scope.dart';
import '../motion/sticky_note_toast.dart';
import 'toggle_mark.dart';

enum _MugAction { owned, wishlist, remove }

/// The long-press menu of a mug in a list: the quick actions that fit its
/// current mark. [context] is the widget that was pressed; [at] is where the
/// press was (the middle of [context] if null, as for a screen reader). The
/// menu is flat and fades in a moment, only after a user action.
///
/// - no mark: mark as owned, add to wishlist
/// - on the wishlist: mark as owned, remove from wishlist
/// - owned: move to wishlist, remove from my shelf
///
/// Removing pins a sticky note with an Undo button that puts the entry back
/// exactly as it was (value, copies, date, note).
Future<void> showMugMenu(BuildContext context, Mug mug, {Offset? at}) async {
  final store = CollectionScope.storeOf(context);
  final mark = store.value.markOf(mug.id);
  final box = context.findRenderObject();
  final overlay = Overlay.of(context).context.findRenderObject();
  if (box is! RenderBox || overlay is! RenderBox || !box.attached) return;
  final origin = at ?? box.localToGlobal(box.size.center(Offset.zero));
  final position = RelativeRect.fromRect(
    origin & Size.zero,
    Offset.zero & overlay.size,
  );
  final fade = AppMotion.of(context).fade;
  final action = await showMenu<_MugAction>(
    context: context,
    position: position,
    elevation: 0,
    semanticLabel: mug.name,
    popUpAnimationStyle: AnimationStyle(duration: fade, reverseDuration: fade),
    items: [
      if (mark != Mark.owned)
        const PopupMenuItem(
          value: _MugAction.owned,
          child: Text(Strings.menuMarkOwned),
        ),
      if (mark != Mark.wishlist)
        PopupMenuItem(
          value: _MugAction.wishlist,
          child: Text(
            mark == Mark.owned ? Strings.menuMoveToWishlist : Strings.wishAdd,
          ),
        ),
      if (mark != null)
        PopupMenuItem(
          value: _MugAction.remove,
          child: Text(
            mark == Mark.owned ? Strings.menuRemoveOwned : Strings.wishRemove,
          ),
        ),
    ],
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case _MugAction.owned:
      toggleMark(context, mug.id, Mark.owned);
    case _MugAction.wishlist:
      toggleMark(context, mug.id, Mark.wishlist);
    case _MugAction.remove:
      final old = store.value.entryOf(mug.id);
      store.unmark(mug.id);
      if (old == null) return;
      // The same call, before the next frame, so [context] is still mounted.
      StickyNoteToast.show(
        context,
        message: old.mark == Mark.owned
            ? Strings.toastRemovedOwned
            : Strings.toastRemovedWishlist,
        tint: StickyTint.lavender,
        actionLabel: Strings.undo,
        onAction: () => store.restore(mug.id, old),
      );
  }
}
