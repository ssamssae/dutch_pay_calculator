import 'dart:async';

import 'package:dutch_pay_calculator/services/purchase_restore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

PurchaseDetails plain(PurchaseStatus status) => PurchaseDetails(
  productID: 'remove_ads',
  verificationData: PurchaseVerificationData(
    localVerificationData: '',
    serverVerificationData: '',
    source: 'test',
  ),
  transactionDate: null,
  status: status,
);

/// 안드로이드 restorePurchases 꼴. 플러그인이 상태를 restored 로 덮은 뒤의 구매.
GooglePlayPurchaseDetails androidReportedRestored(
  PurchaseStateWrapper playState,
) {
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
  ).single..status = PurchaseStatus.restored;
  return details;
}

void main() {
  late StreamController<List<PurchaseDetails>> stream;

  setUp(() => stream = StreamController<List<PurchaseDetails>>.broadcast());
  tearDown(() => stream.close());

  Future<RestoreResult> run(Future<void> Function() request) => restorePurchase(
    productId: 'remove_ads',
    purchases: stream.stream,
    isAvailable: () async => true,
    requestRestore: request,
    timeout: const Duration(milliseconds: 20),
    resultGrace: const Duration(milliseconds: 20),
  );

  // ① 안드로이드가 대기 구매를 restored 로 덮어 보내면 승인 대기.
  test(
    'android pending payment reported as restored waits for approval',
    () async {
      expect(
        await run(() async {
          stream.add([androidReportedRestored(PurchaseStateWrapper.pending)]);
        }),
        RestoreResult.pending,
      );
    },
  );

  // ② 상태 pending 만 오고 결론 없이 기다림이 끝나면 승인 대기.
  test(
    'plain pending purchase that never concludes waits for approval',
    () async {
      expect(
        await run(() async {
          stream.add([plain(PurchaseStatus.pending)]);
        }),
        RestoreResult.pending,
      );
    },
  );

  // ③ 같은 묶음에 결제 완료 구매가 있으면 복원이 대기보다 먼저.
  test('paid purchase in the same batch wins over pending payment', () async {
    expect(
      await run(() async {
        stream.add([
          androidReportedRestored(PurchaseStateWrapper.pending),
          androidReportedRestored(PurchaseStateWrapper.purchased),
        ]);
      }),
      RestoreResult.restored,
    );
  });

  // ④ 빈 묶음은 내역 없음.
  test('empty batch is still no purchases', () async {
    expect(
      await run(() async {
        stream.add([]);
      }),
      RestoreResult.noPurchases,
    );
  });

  // ⑤ 안내 글.
  test('pending message tells the user to restore again after approval', () {
    expect(RestoreResult.pending.message, '결제 승인을 기다리고 있어요. 승인된 뒤 다시 복원해 주세요');
  });
}
