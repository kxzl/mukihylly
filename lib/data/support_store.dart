import 'dart:async';

import 'package:flutter/foundation.dart';

import '../logic/tip_credits.dart';
import 'collection_store.dart';
import 'purchase_gateway.dart';

/// Where the tip products stand.
enum SupportStatus {
  /// The store has not been asked yet.
  idle,

  /// Waiting for the store's answer.
  loading,

  /// At least one tip product is on sale.
  ready,

  /// No store, no network, or the products do not exist: tips are off. The
  /// rest of the app does not care.
  unavailable,
}

/// A short message about the last purchase attempt that nothing was
/// delivered for.
enum SupportNotice { none, pending, cancelled, failed }

/// Something the Thanks screen should react to at once.
enum SupportEvent {
  /// A new tip went through: offer the scene picker.
  purchased,
}

/// The tips: loads the products, starts purchases, records what the store
/// confirms and hands out scenes. A tip only adds one scene to
/// `AppSettings.unlockedScenes`; no other part of the app reads it.
///
/// There is no account and no server. The store's answer is trusted, and the
/// store keeps the purchases (they are non-consumable), so after a reinstall
/// [restore] brings them back.
class SupportStore extends ChangeNotifier {
  SupportStore({required this.gateway, required this.collection});

  final PurchaseGateway gateway;

  /// Where the confirmed tips and the unlocked scenes are saved.
  final CollectionStore collection;

  SupportStatus _status = SupportStatus.idle;
  List<TipProduct> _products = const [];
  SupportNotice _notice = SupportNotice.none;
  final Set<String> _pending = {};
  final StreamController<SupportEvent> _events = StreamController.broadcast();
  StreamSubscription<PurchaseUpdate>? _subscription;
  Future<void>? _loading;
  bool _restored = false;
  bool _disposed = false;

  SupportStatus get status => _status;

  /// The products the store knows, smallest tip first. Empty until [load].
  List<TipProduct> get products => _products;

  SupportNotice get notice => _notice;

  /// Whether the store is still confirming a purchase of [productId].
  bool isPending(String productId) => _pending.contains(productId);

  /// Whether the store has confirmed the tip [productId].
  bool isOwned(String productId) =>
      collection.value.settings.ownedTips.contains(productId);

  /// Scenes the user may still pick.
  int get credits => tipCredits(collection.value.settings);

  /// Things the screen reacts to once.
  Stream<SupportEvent> get events => _events.stream;

  /// Starts listening to the store's purchase messages. Call it once, after
  /// the first frame: the store may hold a purchase from an earlier run (a
  /// slow card that has now cleared) and delivers it here.
  void start() {
    _subscription ??= gateway.updates.listen(
      (update) => unawaited(_handle(update)),
      onError: (Object _) {},
    );
  }

  /// Called when the Thanks screen opens: asks the store for the products
  /// once, then once for earlier purchases (the reinstall case).
  Future<void> open() async {
    await load();
    if (_status == SupportStatus.ready && !_restored) {
      _restored = true;
      await gateway.restore();
    }
  }

  /// Asks the store for the three products. A store that cannot be reached
  /// can be asked again by the next call.
  Future<void> load() {
    if (_status == SupportStatus.ready) return Future.value();
    return _loading ??= _load().whenComplete(() => _loading = null);
  }

  Future<void> _load() async {
    _setStatus(SupportStatus.loading);
    final result = await gateway.loadProducts(TipIds.all.toSet());
    if (_disposed) return;
    final byId = {for (final p in result.products) p.id: p};
    _products = [
      for (final id in TipIds.all)
        if (byId[id] != null) byId[id]!,
    ];
    _setStatus(
      result.storeAvailable && _products.isNotEmpty
          ? SupportStatus.ready
          : SupportStatus.unavailable,
    );
  }

  /// Opens the store's purchase dialog for [product]. The outcome arrives
  /// through [start]'s listener.
  Future<void> buy(TipProduct product) async {
    _setNotice(SupportNotice.none);
    final started = await gateway.buy(product);
    if (!started) _setNotice(SupportNotice.failed);
  }

  /// Asks the store for earlier purchases ("Restore" button).
  Future<void> restore() async {
    _setNotice(SupportNotice.none);
    await gateway.restore();
  }

  /// Unlocks the tip scene [sceneId] with one credit. False if there is no
  /// credit, the id is not a locked tip scene, or it is already unlocked.
  bool chooseScene(String sceneId) {
    final settings = collection.value.settings;
    if (credits < 1) return false;
    if (!lockedTipScenes(settings).any((scene) => scene.id == sceneId)) {
      return false;
    }
    collection.updateSettings(
      (s) => s.copyWith(unlockedScenes: [...s.unlockedScenes, sceneId]),
    );
    notifyListeners();
    return true;
  }

  Future<void> _handle(PurchaseUpdate update) async {
    if (_disposed || !TipIds.all.contains(update.productId)) return;
    switch (update.outcome) {
      case PurchaseOutcome.pending:
        _pending.add(update.productId);
        _setNotice(SupportNotice.pending);
      case PurchaseOutcome.purchased || PurchaseOutcome.restored:
        _pending.remove(update.productId);
        final isNew = !isOwned(update.productId);
        if (isNew) {
          collection.updateSettings(
            (s) => s.copyWith(ownedTips: [...s.ownedTips, update.productId]),
          );
        }
        // Confirm to the store only after the tip is recorded.
        if (update.needsCompletion) await gateway.complete(update);
        if (_disposed) return;
        _setNotice(SupportNotice.none);
        if (isNew && update.outcome == PurchaseOutcome.purchased) {
          _events.add(SupportEvent.purchased);
        }
        notifyListeners();
      case PurchaseOutcome.cancelled:
        _pending.remove(update.productId);
        _setNotice(SupportNotice.cancelled);
        if (update.needsCompletion) await gateway.complete(update);
      case PurchaseOutcome.failed:
        _pending.remove(update.productId);
        _setNotice(SupportNotice.failed);
        if (update.needsCompletion) await gateway.complete(update);
    }
  }

  void _setStatus(SupportStatus status) {
    if (_disposed || _status == status) return;
    _status = status;
    notifyListeners();
  }

  void _setNotice(SupportNotice notice) {
    if (_disposed) return;
    _notice = notice;
    notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_subscription?.cancel());
    unawaited(_events.close());
    super.dispose();
  }
}
