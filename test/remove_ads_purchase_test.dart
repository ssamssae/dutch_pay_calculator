import 'dart:async';

import 'package:dutch_pay_calculator/services/remove_ads_purchase.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

/// 「광고 제거」를 눌렀을 때 스토어 상태마다 안내할 결과가 나오는지 본다 (T-261203-144).
/// 예전에는 연결 실패·상품 없음·결제 실패·취소 때 아무 반응이 없었다.
const _id = 'remove_ads';

PurchaseDetails _purchase(String id, PurchaseStatus status) => PurchaseDetails(
  productID: id,
  verificationData: PurchaseVerificationData(
    localVerificationData: '',
    serverVerificationData: '',
    source: 'test',
  ),
  transactionDate: null,
  status: status,
);

final _product = ProductDetails(
  id: _id,
  title: '광고 제거',
  description: '',
  price: '₩1,100',
  rawPrice: 1100,
  currencyCode: 'KRW',
);

void main() {
  late StreamController<List<PurchaseDetails>> stream;
  setUp(() => stream = StreamController<List<PurchaseDetails>>.broadcast());
  tearDown(() => stream.close());

  Future<BuyResult> run({
    bool available = true,
    ProductDetailsResponse? response,
    Future<bool> Function()? buy,
    Duration resultTimeout = const Duration(seconds: 1),
  }) => buyProduct(
    productId: _id,
    purchases: stream.stream,
    isAvailable: () async => available,
    queryProducts: (ids) async =>
        response ??
        ProductDetailsResponse(productDetails: [_product], notFoundIDs: []),
    buy: (_) => (buy ?? () async => true)(),
    storeTimeout: const Duration(seconds: 1),
    resultTimeout: resultTimeout,
  );

  /// 결제 요청이 끝난 뒤 스토어 결과가 늦게 오는 모양(StoreKit2·Play 공통).
  Future<bool> Function() emitLater(PurchaseStatus status, {String id = _id}) =>
      () async {
        Timer(
          const Duration(milliseconds: 5),
          () => stream.add([_purchase(id, status)]),
        );
        return true;
      };

  test('스토어 연결이 안 되면 연결 안내', () async {
    expect(await run(available: false), BuyResult.unavailable);
    expect(BuyResult.unavailable.message, '지금은 스토어에 연결할 수 없어요');
  });

  test('상품을 못 찾으면 상품 안내', () async {
    final result = await run(
      response: ProductDetailsResponse(productDetails: [], notFoundIDs: [_id]),
    );
    expect(result, BuyResult.productNotFound);
  });

  test('상품 조회 오류는 연결 안내', () async {
    final result = await run(
      response: ProductDetailsResponse(
        productDetails: [],
        notFoundIDs: [],
        error: IAPError(source: 'test', code: 'offline', message: 'offline'),
      ),
    );
    expect(result, BuyResult.unavailable);
  });

  test('결제 성공은 성공', () async {
    expect(
      await run(buy: emitLater(PurchaseStatus.purchased)),
      BuyResult.purchased,
    );
  });

  test('결제 취소는 취소 안내', () async {
    expect(
      await run(buy: emitLater(PurchaseStatus.canceled)),
      BuyResult.canceled,
    );
  });

  test('결제 오류는 실패 안내', () async {
    expect(await run(buy: emitLater(PurchaseStatus.error)), BuyResult.failed);
  });

  test('승인 대기는 대기 안내', () async {
    expect(
      await run(buy: emitLater(PurchaseStatus.pending)),
      BuyResult.pending,
    );
  });

  test('다른 상품 결과는 무시하고 이 상품 결과를 기다린다', () async {
    final result = await run(
      buy: () async {
        stream.add([_purchase('other', PurchaseStatus.canceled)]);
        Timer(
          const Duration(milliseconds: 5),
          () => stream.add([_purchase(_id, PurchaseStatus.purchased)]),
        );
        return true;
      },
    );
    expect(result, BuyResult.purchased);
  });

  test('결제 창을 못 열면 실패 안내', () async {
    expect(await run(buy: () async => false), BuyResult.failed);
  });

  test('결제 요청 예외는 실패 안내', () async {
    expect(
      await run(buy: () async => throw StateError('storekit')),
      BuyResult.failed,
    );
  });

  test('결과가 끝내 안 오면 로딩을 멈추고 미수신 안내', () async {
    final result = await run(
      buy: () async => true,
      resultTimeout: const Duration(milliseconds: 30),
    );
    expect(result, BuyResult.noResult);
    expect(stream.hasListener, isFalse);
  });

  test('안내 문구는 모두 한국어로 비어 있지 않다', () {
    for (final r in BuyResult.values) {
      expect(r.message, isNotEmpty, reason: r.name);
      expect(RegExp(r'[A-Za-z]').hasMatch(r.message), isFalse, reason: r.name);
    }
  });
}
