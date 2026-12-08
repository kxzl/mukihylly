import 'dart:async';

/// One tip product as the store describes it. The price is the store's own
/// text (currency and format of the user's country), never ours.
class TipProduct {
  const TipProduct({
    required this.id,
    required this.price,
    this.title = '',
    this.native,
  });

  /// The product id from Play Console.
  final String id;

  /// The store's price text, for example "kr 35.00".
  final String price;

  /// The store's own title. Not shown: the screen uses its own tier names.
  final String title;

  /// What the real gateway needs to start a purchase. Opaque to the rest.
  final Object? native;
}

/// What the store told us about the tip products.
class ProductsResult {
  const ProductsResult({
    this.products = const [],
    this.notFound = const [],
    this.storeAvailable = true,
  });

  /// A store that cannot be used at all: no Play services, no network.
  static const ProductsResult unavailable = ProductsResult(
    storeAvailable: false,
  );

  final List<TipProduct> products;

  /// Ids the store does not know (not created, or not active yet).
  final List<String> notFound;

  /// False when the store itself could not be reached.
  final bool storeAvailable;
}

/// What happened to one purchase.
enum PurchaseOutcome {
  /// The store is waiting (a slow card, a parent's approval). Nothing is
  /// delivered yet.
  pending,

  /// A new purchase went through.
  purchased,

  /// An earlier purchase came back after [PurchaseGateway.restore].
  restored,

  /// The user closed the store dialog.
  cancelled,

  /// The store reported an error.
  failed,
}

/// One message on [PurchaseGateway.updates].
class PurchaseUpdate {
  const PurchaseUpdate({
    required this.productId,
    required this.outcome,
    this.needsCompletion = false,
    this.native,
  });

  final String productId;
  final PurchaseOutcome outcome;

  /// True while the store still waits for the app to confirm delivery. Hand
  /// the update to [PurchaseGateway.complete] once the tip is recorded. On
  /// Play a purchase that is not confirmed within three days is refunded.
  final bool needsCompletion;

  /// What the real gateway needs to complete the purchase. Opaque.
  final Object? native;
}

/// The one door to the store. The app talks to this interface only; the real
/// version wraps the official `in_app_purchase` plugin, tests use a fake, and
/// StoreKit on iPhone can plug in later behind the same calls.
abstract class PurchaseGateway {
  /// Purchases as they change: new ones, restored ones, pending and failed
  /// ones. It may also deliver purchases the store was still holding from an
  /// earlier run.
  Stream<PurchaseUpdate> get updates;

  /// Asks the store for the products with [ids]. Never throws: an unusable
  /// store gives [ProductsResult.unavailable].
  Future<ProductsResult> loadProducts(Set<String> ids);

  /// Opens the store's purchase dialog for [product]. The result arrives on
  /// [updates]. False if the dialog could not be started.
  Future<bool> buy(TipProduct product);

  /// Asks the store for purchases this account has made before. They arrive
  /// on [updates] as [PurchaseOutcome.restored]. False if the store could not
  /// be asked.
  Future<bool> restore();

  /// A quiet look, at every start of the app, for purchases that were not
  /// delivered yet (a slow payment that cleared while the app was closed).
  /// They arrive on [updates]. Never shows anything to the user and never
  /// throws.
  Future<void> refresh();

  /// Tells the store that [update] has been delivered.
  Future<void> complete(PurchaseUpdate update);
}

/// The gateway of a phone with no store (Linux, web, a test that wants no
/// store). Every call says "no store" and does nothing.
class UnavailablePurchaseGateway implements PurchaseGateway {
  const UnavailablePurchaseGateway();

  @override
  Stream<PurchaseUpdate> get updates => const Stream.empty();

  @override
  Future<ProductsResult> loadProducts(Set<String> ids) async =>
      ProductsResult.unavailable;

  @override
  Future<bool> buy(TipProduct product) async => false;

  @override
  Future<bool> restore() async => false;

  @override
  Future<void> refresh() async {}

  @override
  Future<void> complete(PurchaseUpdate update) async {}
}
