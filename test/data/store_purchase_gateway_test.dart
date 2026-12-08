import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:mukihylly/data/purchase_gateway.dart';
import 'package:mukihylly/data/store_purchase_gateway.dart';

PurchaseDetails purchase(PurchaseStatus status, {bool pending = false}) {
  final details = PurchaseDetails(
    productID: 'tip_small',
    verificationData: PurchaseVerificationData(
      localVerificationData: '',
      serverVerificationData: '',
      source: 'test',
    ),
    transactionDate: null,
    status: status,
  );
  details.pendingCompletePurchase = pending;
  return details;
}

void main() {
  group('the plugin purchase becomes our update', () {
    const expected = {
      PurchaseStatus.pending: PurchaseOutcome.pending,
      PurchaseStatus.purchased: PurchaseOutcome.purchased,
      PurchaseStatus.restored: PurchaseOutcome.restored,
      PurchaseStatus.canceled: PurchaseOutcome.cancelled,
      PurchaseStatus.error: PurchaseOutcome.failed,
    };
    for (final entry in expected.entries) {
      test('${entry.key.name} is ${entry.value.name}', () {
        final update = StorePurchaseGateway.updateFrom(purchase(entry.key));
        expect(update.outcome, entry.value);
        expect(update.productId, 'tip_small');
      });
    }

    test('the completion flag and the native purchase are kept', () {
      final details = purchase(PurchaseStatus.purchased, pending: true);
      final update = StorePurchaseGateway.updateFrom(details);
      expect(update.needsCompletion, isTrue);
      expect(update.native, same(details));
    });
  });

  group('Android purchases', () {
    GooglePlayPurchaseDetails play(
      PurchaseStateWrapper state,
      PurchaseStatus status, {
      bool acknowledged = false,
    }) => GooglePlayPurchaseDetails(
      productID: 'tip_small',
      verificationData: PurchaseVerificationData(
        localVerificationData: '',
        serverVerificationData: 'token',
        source: 'test',
      ),
      transactionDate: null,
      status: status,
      billingClientPurchase: PurchaseWrapper(
        orderId: 'order',
        packageName: 'pkg',
        purchaseTime: 0,
        purchaseToken: 'token',
        signature: '',
        products: const ['tip_small'],
        isAutoRenewing: false,
        originalJson: '{}',
        isAcknowledged: acknowledged,
        purchaseState: state,
      ),
    );

    test('a pending payment that comes back through restore stays pending', () {
      // Play's restore marks everything it finds as restored.
      final update = StorePurchaseGateway.updateFrom(
        play(PurchaseStateWrapper.pending, PurchaseStatus.restored),
      );
      expect(update.outcome, PurchaseOutcome.pending);
      expect(update.needsCompletion, isFalse);
    });

    test('a paid purchase that comes back through restore is restored', () {
      final update = StorePurchaseGateway.updateFrom(
        play(PurchaseStateWrapper.purchased, PurchaseStatus.restored),
      );
      expect(update.outcome, PurchaseOutcome.restored);
      expect(update.needsCompletion, isTrue);
    });

    test('an acknowledged purchase needs no completion', () {
      final update = StorePurchaseGateway.updateFrom(
        play(
          PurchaseStateWrapper.purchased,
          PurchaseStatus.restored,
          acknowledged: true,
        ),
      );
      expect(update.needsCompletion, isFalse);
    });

    test(
      'a cancelled purchase with an empty product id keeps the empty id',
      () {
        final details = PurchaseDetails(
          productID: '',
          verificationData: PurchaseVerificationData(
            localVerificationData: '',
            serverVerificationData: '',
            source: 'test',
          ),
          transactionDate: null,
          status: PurchaseStatus.canceled,
        );
        final update = StorePurchaseGateway.updateFrom(details);
        expect(update.productId, '');
        expect(update.outcome, PurchaseOutcome.cancelled);
      },
    );
  });

  test('this phone (a test host) gets the gateway with no store', () {
    expect(
      StorePurchaseGateway.forThisPhone(),
      isA<UnavailablePurchaseGateway>(),
    );
  });
}
