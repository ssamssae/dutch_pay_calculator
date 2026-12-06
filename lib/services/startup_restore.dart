import 'dart:async';

import 'package:flutter/foundation.dart';

/// 앱을 켤 때 하는 스토어 연결 확인 + 구매 복원.
///
/// `main()` 이 이 결과를 기다린 뒤 `runApp` 한다. 그래서 연결 확인·복원이 예외를
/// 던지거나 [timeout] 안에 끝나지 않아도 로그 한 줄만 남기고 정상으로 끝난다
/// (T-261206-104). 시간 제한은 연결 확인과 복원을 합친 전체에 건다.
/// 늦게 온 복원 결과는 미리 걸어 둔 구매 스트림 구독이 받는다.
Future<void> runStartupRestore({
  required Future<bool> Function() isAvailable,
  required Future<void> Function() requestRestore,
  Duration timeout = const Duration(seconds: 5),
}) async {
  try {
    await () async {
      if (!await isAvailable()) return;
      await requestRestore();
    }().timeout(timeout);
  } catch (e) {
    debugPrint('[IapService] startup restore skipped: $e');
  }
}
