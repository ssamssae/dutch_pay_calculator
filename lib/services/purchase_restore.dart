import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';

import 'purchase_entitlement.dart';

enum RestoreResult {
  restored('구매 내역을 복원했습니다'),
  noPurchases('복원할 구매 내역이 없습니다'),
  unavailable('지금은 스토어에 연결할 수 없어요'),
  failed('구매 복원을 확인하지 못했어요. 잠시 후 다시 시도해 주세요'),
  pending('결제 승인을 기다리고 있어요. 승인된 뒤 다시 복원해 주세요');

  const RestoreResult(this.message);
  final String message;
}

/// Request completion alone does not prove that a purchase was restored.
///
/// iOS StoreKit2 는 복원할 구매가 없으면 결과 목록을 하나도 보내지 않고 요청만
/// 정상 종료한다. 있는 구매도 요청 종료 뒤에 늦게 올 수 있다. 그래서 요청이 끝나면
/// [resultGrace] 만큼 더 기다리고, 그동안 아무 결과도 없으면 「복원할 내역 없음」
/// 으로 본다 (T-261203-144). 30초 기다린 뒤 「확인하지 못했어요」로 잘못 안내하지 않는다.
Future<RestoreResult> restorePurchase({
  required String productId,
  required Stream<List<PurchaseDetails>> purchases,
  required Future<bool> Function() isAvailable,
  required Future<void> Function() requestRestore,
  Duration timeout = const Duration(seconds: 30),
  Duration resultGrace = const Duration(seconds: 3),
}) async {
  final received = Completer<void>();
  var restored = false;
  var failed = false;
  var awaitingPayment = false;
  var completedBatch = false;
  var sawBatch = false;
  StreamSubscription<List<PurchaseDetails>>? subscription;
  try {
    if (!await isAvailable().timeout(timeout)) {
      return RestoreResult.unavailable;
    }
    subscription = purchases.listen(
      (batch) {
        sawBatch = true;
        final matching = batch.where((p) => p.productID == productId);
        failed |= matching.any(
          (p) =>
              p.status == PurchaseStatus.error ||
              p.status == PurchaseStatus.canceled,
        );
        restored |= matching.any(
          (p) => p.status == PurchaseStatus.restored && grantsRemoveAds(p),
        );
        awaitingPayment |= matching.any(isAwaitingPayment);
        completedBatch |=
            batch.isEmpty ||
            batch.every((p) => p.status == PurchaseStatus.restored);
        if ((failed || restored || completedBatch) && !received.isCompleted) {
          received.complete();
        }
      },
      onError: (Object error) {
        failed = true;
        if (!received.isCompleted) received.complete();
      },
    );
    await requestRestore().timeout(timeout);
    try {
      await received.future.timeout(resultGrace);
    } on TimeoutException {
      // 대기 구매를 봤으면 승인 대기. 그 외 결론 없는 결과는 확인 실패,
      // 아무것도 없으면 내역 없음.
      if (awaitingPayment) return RestoreResult.pending;
      return sawBatch ? RestoreResult.failed : RestoreResult.noPurchases;
    }
    // Drain queued stream callbacks before interpreting the completed request.
    await Future<void>.delayed(Duration.zero);
    if (failed) return RestoreResult.failed;
    if (restored) return RestoreResult.restored;
    if (awaitingPayment) return RestoreResult.pending;
    return RestoreResult.noPurchases;
  } catch (_) {
    return RestoreResult.failed;
  } finally {
    await subscription?.cancel();
  }
}
