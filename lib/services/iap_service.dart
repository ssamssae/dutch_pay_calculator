import 'dart:async';
import 'dart:io';

import 'purchase_entitlement.dart';
import 'purchase_restore.dart';
import 'remove_ads_purchase.dart';
import 'startup_restore.dart';
export 'purchase_restore.dart' show RestoreResult;
export 'remove_ads_purchase.dart' show BuyResult;

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 광고 제거 비소모성(non-consumable) 인앱결제.
///
/// 구매(또는 복원) 시 [adsRemoved] 를 true 로 바꾸고 SharedPreferences 에 persist 한다.
/// 배너 위젯이 [adsRemoved] 를 구독하므로 구매 즉시 광고가 사라진다.
/// 비소모성 상품이 스토어에 등록돼 있어야 실제 구매가 동작한다(상품 등록은 별도 게이트,
/// 코드는 등록 전에도 안전). productId 는 플랫폼별로 다르다 — Android(Play)는 앱 단위
/// 스코프라 `remove_ads`, iOS(ASC)는 productId 가 개발자계정 전역 유일이라 reverse-DNS
/// 네임스페이스 `com.daejongkang.dutchpay.remove_ads` 를 쓴다 (메모요가 `remove_ads` 선점).
class IapService {
  static final String removeAdsProductId = Platform.isIOS
      ? 'com.daejongkang.dutchpay.remove_ads'
      : 'remove_ads';
  static const String _prefsKey = 'iap_ads_removed';

  /// 광고 제거 여부. ValueListenableBuilder 로 구독해 구매 즉시 UI 반영.
  static final ValueNotifier<bool> adsRemoved = ValueNotifier<bool>(false);

  static final InAppPurchase _iap = InAppPurchase.instance;
  static StreamSubscription<List<PurchaseDetails>>? _sub;

  /// 앱 시작 시 1회 호출. persist 값 복원 + 구매 스트림 구독 + 기존 구매 복원.
  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    adsRemoved.value = prefs.getBool(_prefsKey) ?? false;

    // 시작 때 스토어 연결이 안 돼도 구독은 먼저 건다. 나중에 연결된 뒤 산 결제도
    // 광고 제거 반영·completePurchase 를 받아야 한다 (T-261203-144).
    _sub ??= _iap.purchaseStream.listen(
      _onPurchaseUpdated,
      onError: (Object e) => debugPrint('[IapService] stream error: $e'),
    );

    // 기기 변경/재설치 시 광고 제거 상태 유지 (비소모성이라 복원 가능).
    await runStartupRestore(
      isAvailable: _iap.isAvailable,
      requestRestore: _iap.restorePurchases,
    );
  }

  /// 광고 제거 결제가 진행 중인지. 설정 화면이 로딩 표시에 쓴다.
  static final ValueNotifier<bool> purchasing = ValueNotifier<bool>(false);

  /// 광고 제거 구매. 결과를 돌려줘 화면이 실패·취소도 안내하게 한다 (T-261203-144).
  static Future<BuyResult> buyRemoveAds() async {
    if (adsRemoved.value) return BuyResult.purchased;
    final result = await buyProduct(
      productId: removeAdsProductId,
      purchases: _iap.purchaseStream,
      isAvailable: _iap.isAvailable,
      queryProducts: _iap.queryProductDetails,
      buy: (param) => _iap.buyNonConsumable(purchaseParam: param),
    );
    if (result != BuyResult.purchased) {
      debugPrint('[IapService] buy $removeAdsProductId: ${result.name}');
    }
    return result;
  }

  /// 구매 복원 — 기기 변경/재설치 후 '광고 제거' 구매를 되살린다.
  static final ValueNotifier<bool> restoring = ValueNotifier<bool>(false);

  static Future<RestoreResult> restorePurchases() async {
    restoring.value = true;
    try {
      return await restorePurchase(
        productId: removeAdsProductId,
        purchases: _iap.purchaseStream,
        isAvailable: _iap.isAvailable,
        requestRestore: _iap.restorePurchases,
      );
    } finally {
      restoring.value = false;
    }
  }

  static Future<void> _onPurchaseUpdated(
    List<PurchaseDetails> purchases,
  ) async {
    for (final purchase in purchases) {
      if (purchase.productID != removeAdsProductId) continue;
      switch (purchase.status) {
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          if (!grantsRemoveAds(purchase)) {
            // 안드로이드 결제 대기 구매 — 돈을 내기 전이라 광고를 지우지 않는다.
            // 구글은 대기 구매 확인(acknowledge)을 받지 않으므로 completePurchase 도
            // 부르지 않는다. 결제가 끝나면 purchased 로 다시 온다 (T-261206-111).
            continue;
          }
          await _setRemoved(true);
          break;
        case PurchaseStatus.error:
          debugPrint('[IapService] purchase error: ${purchase.error}');
          break;
        default: // pending / canceled — 안내는 buyRemoveAds 결과로 화면이 띄운다
          break;
      }
      if (purchase.pendingCompletePurchase) {
        await _iap.completePurchase(purchase);
      }
    }
  }

  static Future<void> _setRemoved(bool value) async {
    adsRemoved.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, value);
  }

  static void dispose() {
    _sub?.cancel();
    _sub = null;
  }
}
