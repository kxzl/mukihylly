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
import '../pencil/pencil.dart';
import '../support_scope.dart';
import '../widgets/sub_page.dart';
import 'thanks/scene_picker.dart';
import 'thanks/text_card.dart';
import 'thanks/wrap_button.dart';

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
    final store = SupportScope.of(context);
    final settings = CollectionScope.of(context).settings;
    final locked = lockedTipScenes(settings);
    return SubPage.slivers(
      title: Strings.thanksTitle,
      gagSpots: const [TextGags.doodle],
      slivers: [
        SliverList.list(
          children: [
            TextSections(
              [Strings.thanksText1, Strings.thanksText2],
              divided: false,
              doodle: PencilDoodleKind.flower,
            ),
            const SizedBox(height: AppSpacing.l),
            switch (store.status) {
              SupportStatus.idle ||
              SupportStatus.loading => TextCard(Strings.tipsLoading),
              SupportStatus.unavailable => TextCard(Strings.tipsUnavailable),
              SupportStatus.ready => _Tips(store: store),
            },
            if (settings.ownedTips.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.m),
              TextCard(Strings.tipsThankYou, strong: true),
            ],
            const SizedBox(height: AppSpacing.s),
            if (store.credits > 0 && locked.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: WrapButton(
                  onPressed: _pickScene,
                  label: Strings.tipChooseScene,
                ),
              )
            else if (locked.isEmpty)
              // No tip scene is left. A tip that is paid for but not used is
              // kept for the next scene; the tip buttons are off meanwhile.
              TextCard(
                store.credits > 0
                    ? Strings.tipsCreditKept
                    : Strings.tipsAllScenes,
              ),
          ],
        ),
      ],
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
    final notice = switch (store.notice) {
      SupportNotice.none => null,
      SupportNotice.pending => Strings.tipNoticePending,
      SupportNotice.cancelled => Strings.tipNoticeCancelled,
      SupportNotice.failed => Strings.tipNoticeFailed,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < store.products.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s),
            child: _TipButton(
              key: ValueKey(store.products[i].id),
              product: store.products[i],
              name: _name(store.products[i].id) ?? store.products[i].title,
              store: store,
              index: i,
            ),
          ),
        if (notice != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s),
            child: TextCard(notice),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: WrapButton(
            primary: false,
            index: store.products.length,
            onPressed: store.restore,
            label: Strings.tipRestore,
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
    required this.index,
  });

  final int index;
  final TipProduct product;
  final String name;
  final SupportStore store;

  @override
  Widget build(BuildContext context) {
    final owned = store.isOwned(product.id);
    final waiting = store.isPending(product.id);
    return WrapButton(
      index: index,
      // Three red pills would shout for money in a free app: a tip is a
      // paper button, and the one primary here is "Choose your scene".
      primary: false,
      // A tip is a one-time product: once paid for, or while the store is
      // still confirming, the button is off.
      onPressed: owned || waiting || !store.canTip
          ? null
          : () => store.buy(product),
      label: owned
          ? Strings.tipOwned(name)
          : waiting
          ? Strings.tipWaiting(name)
          : Strings.tipButton(name, product.price),
    );
  }
}
