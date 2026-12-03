import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 공유 시 첨부할 입금 계좌번호를 기기에 저장한다 (하이브리드).
///
/// 설정 탭에서 미리 저장해두거나, 공유 시 비어 있으면 팝업으로 입력받아
/// 저장한다. 한 번 저장하면 다음 공유부터는 팝업 없이 저장값을 사용한다.
/// 서버 전송 없이 SharedPreferences 에만 보관한다.
class AccountService {
  static const String _prefsKey = 'share_account';
  static const String _skipPromptKey = 'share_account_prompt_skipped';

  /// 현재 저장된 계좌 문자열. 미설정이면 ''. UI 구독용.
  static final ValueNotifier<String> account = ValueNotifier<String>('');

  /// 공유 때 계좌 창에서 「계좌 없이 공유」를 한 번 고르면 true.
  /// 그 뒤 공유에서는 계좌 창을 다시 띄우지 않는다. 계좌는 설정에서 등록한다.
  static bool sharePromptSkipped = false;

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    account.value = prefs.getString(_prefsKey) ?? '';
    sharePromptSkipped = prefs.getBool(_skipPromptKey) ?? false;
  }

  static bool get hasAccount => account.value.trim().isNotEmpty;

  /// 공유 전에 계좌 창을 띄울지. 계좌가 없고 건너뛴 적도 없을 때만 묻는다.
  static bool get shouldAskOnShare => !hasAccount && !sharePromptSkipped;

  static Future<void> skipSharePrompt() async {
    sharePromptSkipped = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_skipPromptKey, true);
  }

  static Future<void> save(String value) async {
    final trimmed = value.trim();
    account.value = trimmed;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, trimmed);
  }

  static Future<void> clear() => save('');
}
