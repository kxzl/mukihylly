import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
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

  test('this phone (a test host) gets the gateway with no store', () {
    expect(
      StorePurchaseGateway.forThisPhone(),
      isA<UnavailablePurchaseGateway>(),
    );
  });
}
