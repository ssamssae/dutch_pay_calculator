import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:dutch_pay_calculator/services/purchase_entitlement.dart';

/// 안드로이드 구매 갱신 꼴. restorePurchases 는 상태를 restored 로 덮어쓴다
/// (in_app_purchase_android 0.5.0 in_app_purchase_android_platform.dart:262-265).
GooglePlayPurchaseDetails androidPurchase({
  required PurchaseStateWrapper playState,
  required PurchaseStatus status,
}) {
  final details = GooglePlayPurchaseDetails.fromPurchase(
    PurchaseWrapper(
      orderId: 'GPA.0000',
      packageName: 'com.daejongkang.dutchpay',
      purchaseTime: 0,
      purchaseToken: 'token',
      signature: 'signature',
      products: const ['remove_ads'],
      isAutoRenewing: false,
      originalJson: '{}',
      isAcknowledged: false,
      purchaseState: playState,
    ),
  ).single;
  details.status = status;
  return details;
}

/// iOS 꼴 — 플랫폼 정보가 없는 일반 PurchaseDetails.
PurchaseDetails plainPurchase(PurchaseStatus status) => PurchaseDetails(
  productID: 'remove_ads',
  verificationData: PurchaseVerificationData(
    localVerificationData: '',
    serverVerificationData: '',
    source: 'test',
  ),
  transactionDate: null,
  status: status,
);

void main() {
  test('android restored but payment still pending does not remove ads', () {
    expect(
      grantsRemoveAds(
        androidPurchase(
          playState: PurchaseStateWrapper.pending,
          status: PurchaseStatus.restored,
        ),
      ),
      isFalse,
    );
  });

  test('android restored and paid removes ads', () {
    expect(
      grantsRemoveAds(
        androidPurchase(
          playState: PurchaseStateWrapper.purchased,
          status: PurchaseStatus.restored,
        ),
      ),
      isTrue,
    );
  });

  test('android purchased and paid removes ads', () {
    expect(
      grantsRemoveAds(
        androidPurchase(
          playState: PurchaseStateWrapper.purchased,
          status: PurchaseStatus.purchased,
        ),
      ),
      isTrue,
    );
  });

  test('plain (iOS) restored purchase removes ads', () {
    expect(grantsRemoveAds(plainPurchase(PurchaseStatus.restored)), isTrue);
  });

  test('pending, error and canceled statuses never remove ads', () {
    for (final status in [
      PurchaseStatus.pending,
      PurchaseStatus.error,
      PurchaseStatus.canceled,
    ]) {
      expect(
        grantsRemoveAds(plainPurchase(status)),
        isFalse,
        reason: '$status',
      );
      expect(
        grantsRemoveAds(
          androidPurchase(
            playState: PurchaseStateWrapper.purchased,
            status: status,
          ),
        ),
        isFalse,
        reason: 'android $status',
      );
    }
  });
}
