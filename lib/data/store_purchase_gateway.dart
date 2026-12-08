import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import 'purchase_gateway.dart';

/// The gateway the app uses: the official `in_app_purchase` plugin (Google Play
/// Billing on Android, StoreKit on iPhone). It talks to the store only when a
/// method is called, never in the constructor.
class StorePurchaseGateway implements PurchaseGateway {
  StorePurchaseGateway([InAppPurchase? plugin]) : _plugin = plugin;

  /// The real store on a phone that has one, otherwise a gateway that says
  /// "no store".
  static PurchaseGateway forThisPhone() {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) {
      return const UnavailablePurchaseGateway();
    }
    return StorePurchaseGateway();
  }

  InAppPurchase? _plugin;
  InAppPurchase get _iap => _plugin ??= InAppPurchase.instance;

  @override
  Stream<PurchaseUpdate> get updates => _iap.purchaseStream.expand(
    (list) => [for (final purchase in list) updateFrom(purchase)],
  );

  @override
  Future<ProductsResult> loadProducts(Set<String> ids) async {
    try {
      if (!await _iap.isAvailable()) return ProductsResult.unavailable;
      final response = await _iap.queryProductDetails(ids);
      if (response.error != null && response.productDetails.isEmpty) {
        return ProductsResult.unavailable;
      }
      return ProductsResult(
        products: [
          for (final d in response.productDetails)
            TipProduct(id: d.id, price: d.price, title: d.title, native: d),
        ],
        notFound: response.notFoundIDs,
      );
    } catch (_) {
      return ProductsResult.unavailable;
    }
  }

  @override
  Future<bool> buy(TipProduct product) async {
    final details = product.native;
    if (details is! ProductDetails) return false;
    try {
      // Non-consumable: the store keeps the purchase, so it can come back
      // with restorePurchases after a reinstall.
      return await _iap.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: details),
      );
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> restore() async {
    try {
      await _iap.restorePurchases();
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> refresh() async {
    // Play delivers nothing by itself at connect time, so ask. StoreKit hands
    // over unfinished transactions as soon as the stream is listened to, and
    // its restore asks for the Apple ID password, so it is not used here.
    if (kIsWeb || !Platform.isAndroid) return;
    await restore();
  }

  @override
  Future<void> complete(PurchaseUpdate update) async {
    final purchase = update.native;
    if (purchase is! PurchaseDetails) return;
    try {
      await _iap.completePurchase(purchase);
    } catch (_) {
      // The store will offer the purchase again at the next start.
    }
  }

  /// Turns the plugin's purchase into our own update. Public for tests.
  ///
  /// Play's restore marks every purchase it finds as restored, also one whose
  /// payment is still pending. That one must not be delivered yet, so the
  /// billing state wins over the status.
  static PurchaseUpdate updateFrom(PurchaseDetails purchase) {
    final stillPending =
        purchase is GooglePlayPurchaseDetails &&
        purchase.billingClientPurchase.purchaseState ==
            PurchaseStateWrapper.pending;
    return PurchaseUpdate(
      productId: purchase.productID,
      outcome: stillPending
          ? PurchaseOutcome.pending
          : switch (purchase.status) {
              PurchaseStatus.pending => PurchaseOutcome.pending,
              PurchaseStatus.purchased => PurchaseOutcome.purchased,
              PurchaseStatus.restored => PurchaseOutcome.restored,
              PurchaseStatus.canceled => PurchaseOutcome.cancelled,
              PurchaseStatus.error => PurchaseOutcome.failed,
            },
      needsCompletion: !stillPending && purchase.pendingCompletePurchase,
      native: purchase,
    );
  }
}
