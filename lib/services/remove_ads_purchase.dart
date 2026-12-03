import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';

/// 「광고 제거」 결제 한 번의 결과. 화면은 [message] 를 안내로 띄운다 (T-261203-144).
enum BuyResult {
  purchased('광고를 제거했어요'),
  pending('결제 승인을 기다리고 있어요. 승인되면 광고가 사라져요'),
  canceled('결제를 취소했어요'),
  unavailable('지금은 스토어에 연결할 수 없어요'),
  productNotFound('지금은 광고 제거 상품을 불러올 수 없어요. 잠시 후 다시 시도해 주세요'),
  failed('결제를 마치지 못했어요. 잠시 후 다시 시도해 주세요'),
  noResult('결제 결과를 아직 받지 못했어요. 결제가 끝나면 광고가 사라져요');

  const BuyResult(this.message);
  final String message;
}

/// 스토어 연결 → 상품 조회 → 결제 창 → 결과 수신까지 한 번에 본다.
///
/// 결제 결과는 결제 요청이 끝난 뒤 구매 스트림으로 늦게 온다(iOS StoreKit2 는 취소·
/// 대기·성공을 모두 스트림으로만 알린다). 그래서 요청 전에 스트림을 먼저 듣고,
/// [resultTimeout] 안에 온 첫 결과로 판정한다. 광고 제거 반영·completePurchase 는
/// IapService 의 상시 구독이 맡는다.
Future<BuyResult> buyProduct({
  required String productId,
  required Stream<List<PurchaseDetails>> purchases,
  required Future<bool> Function() isAvailable,
  required Future<ProductDetailsResponse> Function(Set<String> ids)
  queryProducts,
  required Future<bool> Function(PurchaseParam param) buy,
  Duration storeTimeout = const Duration(seconds: 30),
  Duration resultTimeout = const Duration(minutes: 5),
}) async {
  final outcome = Completer<BuyResult>();
  StreamSubscription<List<PurchaseDetails>>? subscription;
  try {
    if (!await isAvailable().timeout(storeTimeout)) {
      return BuyResult.unavailable;
    }
    final response = await queryProducts({productId}).timeout(storeTimeout);
    if (response.productDetails.isEmpty) {
      return response.error == null
          ? BuyResult.productNotFound
          : BuyResult.unavailable;
    }

    subscription = purchases.listen(
      (batch) {
        for (final purchase in batch) {
          if (outcome.isCompleted) return;
          final result = _resultFor(purchase, productId);
          if (result != null) outcome.complete(result);
        }
      },
      onError: (Object error) {
        if (!outcome.isCompleted) outcome.complete(BuyResult.failed);
      },
    );

    var started = false;
    try {
      started = await buy(
        PurchaseParam(productDetails: response.productDetails.first),
      );
    } catch (_) {
      started = false;
    }
    if (!started) {
      // 요청 실패와 함께 스트림이 먼저 이유(취소 등)를 보냈으면 그 결과를 쓴다.
      await Future<void>.delayed(Duration.zero);
      return outcome.isCompleted ? await outcome.future : BuyResult.failed;
    }
    return await outcome.future.timeout(
      resultTimeout,
      onTimeout: () => BuyResult.noResult,
    );
  } on TimeoutException {
    return BuyResult.unavailable;
  } catch (_) {
    return BuyResult.failed;
  } finally {
    await subscription?.cancel();
  }
}

/// 구매 스트림의 결과 하나를 이 결제의 판정으로 바꾼다. 판정에 쓰지 않으면 null.
///
/// 안드로이드(in_app_purchase_android)는 결제 창 취소·구매 없는 오류를 productID 가
/// 빈 자리표시 결과로 보낸다. 빈 ID 의 취소·오류만 이 결제의 결과로 보고, 빈 ID 의
/// 성공·대기·복원은 어느 상품인지 몰라 이 상품 결과를 계속 기다린다.
BuyResult? _resultFor(PurchaseDetails purchase, String productId) {
  if (purchase.productID.isEmpty) {
    return switch (purchase.status) {
      PurchaseStatus.canceled => BuyResult.canceled,
      PurchaseStatus.error => BuyResult.failed,
      _ => null,
    };
  }
  if (purchase.productID != productId) return null;
  return switch (purchase.status) {
    PurchaseStatus.purchased || PurchaseStatus.restored => BuyResult.purchased,
    PurchaseStatus.pending => BuyResult.pending,
    PurchaseStatus.canceled => BuyResult.canceled,
    PurchaseStatus.error => BuyResult.failed,
  };
}
