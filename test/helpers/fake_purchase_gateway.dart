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
  });

  /// What [loadProducts] answers.
  ProductsResult result;

  /// How the next [buy] ends.
  PurchaseOutcome buyOutcome;

  /// Product ids that [restore] brings back.
  List<String> restoreProductIds;

  /// Whether the updates ask for completion, as Play does until acknowledged.
  bool needsCompletion;

  final StreamController<PurchaseUpdate> _controller =
      StreamController.broadcast();

  int loadCalls = 0;
  int restoreCalls = 0;
  bool buyStarts = true;
  final List<String> bought = [];
  final List<PurchaseUpdate> completed = [];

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
    scheduleMicrotask(
      () => emit(
        PurchaseUpdate(
          productId: product.id,
          outcome: buyOutcome,
          needsCompletion: needsCompletion,
        ),
      ),
    );
    return true;
  }

  @override
  Future<void> restore() async {
    restoreCalls++;
    for (final id in restoreProductIds) {
      emit(
        PurchaseUpdate(
          productId: id,
          outcome: PurchaseOutcome.restored,
          needsCompletion: needsCompletion,
        ),
      );
    }
  }

  @override
  Future<void> complete(PurchaseUpdate update) async => completed.add(update);

  Future<void> close() => _controller.close();
}
