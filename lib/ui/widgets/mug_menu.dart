// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../models/collection_entry.dart';
import '../../models/mug.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../collection_scope.dart';
import '../motion/sticky_note_toast.dart';
import '../pencil/pencil.dart';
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
  // A global point is turned into the overlay's own space: the overlay may be
  // drawn bigger than the screen (the size setting).
  final origin = overlay.globalToLocal(
    at ?? box.localToGlobal(box.size.center(Offset.zero)),
  );
  final position = RelativeRect.fromRect(
    origin & Size.zero,
    Offset.zero & overlay.size,
  );
  final fade = AppMotion.of(context).fade;
  // Paper at no alpha: the route's own sheet is invisible.
  final clear = context.pencil.colors.paper.withAlpha(0);
  final action = await showMenu<_MugAction>(
    context: context,
    position: position,
    // The menu is a few cut-out cards on the page: the route's own paper is
    // transparent, with no outline, shadow or tint.
    elevation: 0,
    color: clear,
    shadowColor: clear,
    surfaceTintColor: clear,
    shape: const RoundedRectangleBorder(),
    menuPadding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
    semanticLabel: mug.localName,
    popUpAnimationStyle: AnimationStyle(duration: fade, reverseDuration: fade),
    items: [
      if (mark != Mark.owned)
        _MenuCard(
          value: _MugAction.owned,
          label: Strings.menuMarkOwned,
          index: 0,
        ),
      if (mark != Mark.wishlist)
        _MenuCard(
          value: _MugAction.wishlist,
          label: mark == Mark.owned
              ? Strings.menuMoveToWishlist
              : Strings.wishAdd,
          index: 1,
        ),
      if (mark != null)
        _MenuCard(
          value: _MugAction.remove,
          label: mark == Mark.owned
              ? Strings.menuRemoveOwned
              : Strings.wishRemove,
          index: 2,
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

/// One action of the menu: a tappable paper card with its label as real text.
class _MenuCard extends PopupMenuEntry<_MugAction> {
  const _MenuCard({
    required this.value,
    required this.label,
    required this.index,
  });

  final _MugAction value;
  final String label;
  final int index;

  @override
  double get height => AppSizes.tap;

  @override
  bool represents(_MugAction? value) => value == this.value;

  @override
  State<_MenuCard> createState() => _MenuCardState();
}

class _MenuCardState extends State<_MenuCard> {
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s,
        vertical: AppSpacing.xs,
      ),
      child: SizedBox(
        width: double.infinity,
        child: PencilCard(
          index: widget.index,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.m,
            vertical: AppSpacing.sm,
          ),
          semanticLabel: widget.label,
          onTap: () => Navigator.of(context).pop(widget.value),
          child: Text(widget.label, style: text.bodyLarge),
        ),
      ),
    );
  }
}
