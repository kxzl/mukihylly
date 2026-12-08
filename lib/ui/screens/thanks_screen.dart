import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/purchase_gateway.dart';
import '../../data/support_store.dart';
import '../../logic/tip_credits.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../collection_scope.dart';
import '../motion/sticky_note_toast.dart';
import '../support_scope.dart';
import '../widgets/sub_page.dart';
import 'thanks/scene_picker.dart';

/// Say thanks: the text and up to three tip buttons with the store's prices.
/// A tip only unlocks one extra scene, which the user picks. If the store is
/// not there, one line says so and the screen has no buttons.
class ThanksScreen extends StatefulWidget {
  const ThanksScreen({super.key});

  @override
  State<ThanksScreen> createState() => _ThanksScreenState();
}

class _ThanksScreenState extends State<ThanksScreen> {
  SupportStore? _store;
  StreamSubscription<SupportEvent>? _events;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = SupportScope.of(context);
    if (identical(store, _store)) return;
    unawaited(_events?.cancel());
    _store = store;
    _events = store.events.listen((event) {
      if (event == SupportEvent.purchased) unawaited(_pickScene());
    });
    // The products are asked for only now, when the screen opens, and not
    // while the tree is being built.
    unawaited(Future.microtask(store.open));
  }

  @override
  void dispose() {
    unawaited(_events?.cancel());
    super.dispose();
  }

  Future<void> _pickScene() async {
    final store = _store;
    if (!mounted || store == null) return;
    final locked = lockedTipScenes(
      CollectionScope.storeOf(context).value.settings,
    );
    if (locked.isEmpty) return;
    final scene = await showScenePicker(context, locked);
    if (scene == null || !mounted || !store.chooseScene(scene.id)) return;
    StickyNoteToast.show(
      context,
      message: Strings.tipSceneUnlocked(scene.title),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final store = SupportScope.of(context);
    final settings = CollectionScope.of(context).settings;
    final locked = lockedTipScenes(settings);
    return SubPage(
      title: Strings.thanksTitle,
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.m),
        children: [
          Text(Strings.thanksText1, style: text.bodyLarge),
          const SizedBox(height: AppSpacing.m),
          Text(Strings.thanksText2, style: text.bodyLarge),
          const SizedBox(height: AppSpacing.l),
          switch (store.status) {
            SupportStatus.idle || SupportStatus.loading => Text(
              Strings.tipsLoading,
              style: text.bodyMedium,
            ),
            SupportStatus.unavailable => Text(
              Strings.tipsUnavailable,
              style: text.bodyMedium,
            ),
            SupportStatus.ready => _Tips(store: store),
          },
          if (settings.ownedTips.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.m),
            Text(Strings.tipsThankYou, style: text.titleMedium),
          ],
          const SizedBox(height: AppSpacing.s),
          if (store.credits > 0 && locked.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: _pickScene,
                child: Text(Strings.tipChooseScene),
              ),
            )
          else if (locked.isEmpty)
            // No tip scene is left. A tip that is paid for but not used is
            // kept for the next scene; the tip buttons are off meanwhile.
            Text(
              store.credits > 0
                  ? Strings.tipsCreditKept
                  : Strings.tipsAllScenes,
              style: text.bodyMedium,
            ),
        ],
      ),
    );
  }
}

/// The tier buttons, the notice about the last attempt and the restore button.
class _Tips extends StatelessWidget {
  const _Tips({required this.store});

  final SupportStore store;

  static String? _name(String id) => switch (id) {
    TipIds.small => Strings.tipSmall,
    TipIds.medium => Strings.tipMedium,
    TipIds.large => Strings.tipBig,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final notice = switch (store.notice) {
      SupportNotice.none => null,
      SupportNotice.pending => Strings.tipNoticePending,
      SupportNotice.cancelled => Strings.tipNoticeCancelled,
      SupportNotice.failed => Strings.tipNoticeFailed,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final product in store.products)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s),
            child: _TipButton(
              key: ValueKey(product.id),
              product: product,
              name: _name(product.id) ?? product.title,
              store: store,
            ),
          ),
        if (notice != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s),
            child: Text(notice, style: text.bodyMedium),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: store.restore,
            child: Text(Strings.tipRestore),
          ),
        ),
      ],
    );
  }
}

class _TipButton extends StatelessWidget {
  const _TipButton({
    super.key,
    required this.product,
    required this.name,
    required this.store,
  });

  final TipProduct product;
  final String name;
  final SupportStore store;

  @override
  Widget build(BuildContext context) {
    final owned = store.isOwned(product.id);
    final waiting = store.isPending(product.id);
    return FilledButton(
      // A tip is a one-time product: once paid for, or while the store is
      // still confirming, the button is off.
      onPressed: owned || waiting || !store.canTip
          ? null
          : () => store.buy(product),
      child: Text(
        owned
            ? Strings.tipOwned(name)
            : waiting
            ? Strings.tipWaiting(name)
            : Strings.tipButton(name, product.price),
      ),
    );
  }
}
