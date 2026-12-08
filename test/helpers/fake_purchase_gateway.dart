import 'dart:async';

import 'package:mukihylly/data/purchase_gateway.dart';

/// The three tips as a fake store sells them, with prices a real store would
/// format its own way.
const List<TipProduct> fakeTips = [
  TipProduct(id: 'tip_small', price: 'kr 15,00', title: 'Small tip (Test)'),
  TipProduct(id: 'tip_medium', price: 'kr 35,00', title: 'Medium tip (Test)'),
  TipProduct(id: 'tip_large', price: 'kr 70,00', title: 'Large tip (Test)'),
];

/// A store that lives in memory. Tests choose what it sells, how a purchase
/// ends and what a restore brings back. It never opens a connection.
class FakePurchaseGateway implements PurchaseGateway {
  FakePurchaseGateway({
    this.result = const ProductsResult(products: fakeTips),
    this.buyOutcome = PurchaseOutcome.purchased,
    this.restoreProductIds = const [],
    this.needsCompletion = true,
    this.emptyIdOnError = false,
    this.refreshProductIds = const [],
  });

  /// What [loadProducts] answers.
  ProductsResult result;

  /// How the next [buy] ends.
  PurchaseOutcome buyOutcome;

  /// Product ids that [restore] brings back.
  List<String> restoreProductIds;

  /// Whether a cancelled or failed purchase arrives with an empty product id,
  /// as it does on Android.
  bool emptyIdOnError;

  /// Product ids that [refresh] delivers as purchased (a payment that cleared
  /// while the app was closed).
  List<String> refreshProductIds;

  /// Whether [restore] works.
  bool restoreOk = true;

  /// Whether the updates ask for completion, as Play does until acknowledged.
  bool needsCompletion;

  final StreamController<PurchaseUpdate> _controller =
      StreamController.broadcast();

  int loadCalls = 0;
  int restoreCalls = 0;
  int refreshCalls = 0;
  bool buyStarts = true;
  final List<String> bought = [];
  final List<PurchaseUpdate> completed = [];

  /// Calls in the order they happened, for tests of ordering.
  final List<String> log = [];

  /// Whether anything listens to [updates] right now.
  bool get isListening => _controller.hasListener;

  @override
  Stream<PurchaseUpdate> get updates => _controller.stream;

  /// Pushes [update] as if the store had sent it.
  void emit(PurchaseUpdate update) => _controller.add(update);

  @override
  Future<ProductsResult> loadProducts(Set<String> ids) async {
    loadCalls++;
    return result;
  }

  @override
  Future<bool> buy(TipProduct product) async {
    bought.add(product.id);
    if (!buyStarts) return false;
    final isError =
        buyOutcome == PurchaseOutcome.cancelled ||
        buyOutcome == PurchaseOutcome.failed;
    scheduleMicrotask(
      () => emit(
        PurchaseUpdate(
          productId: isError && emptyIdOnError ? '' : product.id,
          outcome: buyOutcome,
          needsCompletion: needsCompletion,
        ),
      ),
    );
    return true;
  }

  @override
  Future<void> refresh() async {
    refreshCalls++;
    for (final id in refreshProductIds) {
      emit(
        PurchaseUpdate(
          productId: id,
          outcome: PurchaseOutcome.purchased,
          needsCompletion: needsCompletion,
        ),
      );
    }
  }

  @override
  Future<bool> restore() async {
    restoreCalls++;
    if (!restoreOk) return false;
    for (final id in restoreProductIds) {
      emit(
        PurchaseUpdate(
          productId: id,
          outcome: PurchaseOutcome.restored,
          needsCompletion: needsCompletion,
        ),
      );
    }
    return true;
  }

  @override
  Future<void> complete(PurchaseUpdate update) async {
    log.add('complete');
    completed.add(update);
  }

  Future<void> close() => _controller.close();
}
