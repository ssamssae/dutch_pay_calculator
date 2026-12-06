import 'dart:async';

import 'package:dutch_pay_calculator/services/startup_restore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

/// 앱을 켤 때 결제 복원이 실패하거나 멈춰도 [runStartupRestore] 는 끝나야 한다.
/// 끝나지 않으면 `main()` 이 `runApp` 까지 못 가 앱이 안 켜진다 (T-261206-104).
void main() {
  late List<String> logs;
  late DebugPrintCallback originalDebugPrint;

  setUp(() {
    logs = <String>[];
    originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) => logs.add('$message');
  });
  tearDown(() => debugPrint = originalDebugPrint);

  // in_app_purchase_android restorePurchases 는 조회 응답이 OK 가 아니면 이 예외를 던진다.
  InAppPurchaseException storeError() => InAppPurchaseException(
    source: 'google_play',
    code: 'restore_failed',
    message: 'billing response not OK',
  );

  test('① 연결 확인이 예외를 던져도 끝나고 복원은 부르지 않는다', () async {
    var restoreCalls = 0;
    await runStartupRestore(
      isAvailable: () async => throw storeError(),
      requestRestore: () async => restoreCalls++,
    );
    expect(restoreCalls, 0);
    expect(logs, hasLength(1));
  });

  test('② 복원이 예외를 던져도 끝난다', () async {
    await runStartupRestore(
      isAvailable: () async => true,
      requestRestore: () async => throw storeError(),
    );
    expect(logs, hasLength(1));
  });

  test('③ 복원이 끝나지 않아도 시간 제한 뒤 끝난다', () async {
    var restoreCalls = 0;
    final never = Completer<void>();
    await runStartupRestore(
      isAvailable: () async => true,
      requestRestore: () {
        restoreCalls++;
        return never.future;
      },
      timeout: const Duration(milliseconds: 50),
    ).timeout(const Duration(seconds: 1));
    expect(restoreCalls, 1);
    expect(logs, hasLength(1));
  });

  test('④ 연결 확인이 false 면 복원을 부르지 않는다', () async {
    var restoreCalls = 0;
    await runStartupRestore(
      isAvailable: () async => false,
      requestRestore: () async => restoreCalls++,
    );
    expect(restoreCalls, 0);
    expect(logs, isEmpty);
  });

  test('⑤ 정상이면 복원을 한 번 부른다', () async {
    var restoreCalls = 0;
    await runStartupRestore(
      isAvailable: () async => true,
      requestRestore: () async => restoreCalls++,
    );
    expect(restoreCalls, 1);
    expect(logs, isEmpty);
  });

  test('⑥ 연결 확인이 끝나지 않아도 시간 제한 뒤 끝난다(시간 제한은 연결 확인까지 합친 전체)', () async {
    var restoreCalls = 0;
    final never = Completer<bool>();
    await runStartupRestore(
      isAvailable: () => never.future,
      requestRestore: () async => restoreCalls++,
      timeout: const Duration(milliseconds: 50),
    ).timeout(const Duration(seconds: 1));
    expect(restoreCalls, 0);
    expect(logs, hasLength(1));
  });
}
