import 'dart:async';

import 'package:dutch_pay_calculator/services/purchase_restore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

const _productId = 'remove_ads';

PurchaseDetails plain(PurchaseStatus status) => PurchaseDetails(
  productID: _productId,
  verificationData: PurchaseVerificationData(
    localVerificationData: '',
    serverVerificationData: '',
    source: 'test',
  ),
  transactionDate: null,
  status: status,
);

GooglePlayPurchaseDetails androidPlay({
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
      products: const [_productId],
      isAutoRenewing: false,
      originalJson: '{}',
      isAcknowledged: false,
      purchaseState: playState,
    ),
  ).single;
  details.status = status;
  return details;
}

void main() {
  late StreamController<List<PurchaseDetails>> stream;

  setUp(() => stream = StreamController<List<PurchaseDetails>>.broadcast());
  tearDown(() => stream.close());

  Future<RestoreResult> run(Future<void> Function() request) => restorePurchase(
    productId: _productId,
    purchases: stream.stream,
    isAvailable: () async => true,
    requestRestore: request,
    timeout: const Duration(milliseconds: 20),
    resultGrace: const Duration(milliseconds: 20),
  );

  // ① 안드로이드 꼴: 플러그인 상태는 restored, 구글 원래 상태는 pending.
  test(
    'android restored purchase with pending play state awaits payment',
    () async {
      expect(
        await run(() async {
          stream.add([
            androidPlay(
              playState: PurchaseStateWrapper.pending,
              status: PurchaseStatus.restored,
            ),
          ]);
        }),
        RestoreResult.pending,
      );
    },
  );

  // ② PurchaseStatus.pending 만 오고 결론 없이 기다림이 끝난다.
  test('plain pending purchase that never concludes awaits payment', () async {
    expect(
      await run(() async {
        stream.add([plain(PurchaseStatus.pending)]);
      }),
      RestoreResult.pending,
    );
  });

  // ③ 같은 묶음에 원래 상태 purchased 가 있으면 복원이 대기보다 먼저다.
  test(
    'purchased play state in the same batch restores before pending',
    () async {
      expect(
        await run(() async {
          stream.add([
            androidPlay(
              playState: PurchaseStateWrapper.pending,
              status: PurchaseStatus.restored,
            ),
            androidPlay(
              playState: PurchaseStateWrapper.purchased,
              status: PurchaseStatus.restored,
            ),
          ]);
        }),
        RestoreResult.restored,
      );
    },
  );

  // ④ 빈 묶음은 내역 없음.
  test('empty batch is still no purchases', () async {
    expect(
      await run(() async {
        stream.add([]);
      }),
      RestoreResult.noPurchases,
    );
  });

  // ⑤ 안내 글자.
  test('pending message asks to restore again after approval', () {
    expect(RestoreResult.pending.message, '결제 승인을 기다리고 있어요. 승인된 뒤 다시 복원해 주세요');
  });
}
