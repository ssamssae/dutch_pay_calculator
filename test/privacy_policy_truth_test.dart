import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 앱 설정의 「개인정보처리방침」이 여는 방침 파일.
/// (lib/screens/settings_screen.dart 의 PolicyScreen assetPath)
const _policyPath = 'docs/legal/privacy-policy.md';

/// 기기에 값을 쓰는(SharedPreferences set*) 코드 파일 → 방침 2절에 꼭 있어야 할 말.
/// lib/ 에 새 저장 코드가 생기면 아래 시험이 실패한다.
/// 그때는 방침 2절에 그 저장을 쉬운 말로 적고, 이 표에 한 줄 더한다.
const _storageFacts = <String, List<String>>{
  // ladder_last_setup_v1 — 참가자·결과
  'lib/ladder/ladder_setup_store.dart': ['사다리'],
  // miniapp_roulette_v2 — 판 이름·항목
  'lib/miniapps/roulette/roulette_controller.dart': ['룰렛'],
  // miniapp_lottery_v1 — 항목·당첨 수
  'lib/miniapps/lottery/lottery_controller.dart': ['제비뽑기'],
  // miniapp_team_v1 — 이름·팀 수
  'lib/miniapps/team/team_controller.dart': ['팀 나누기'],
  // share_account · share_account_prompt_skipped
  'lib/services/account_service.dart': ['입금 계좌번호', '계좌 없이 공유'],
  // ads_first_seen_ms — 설치 시각(없으면 처음 연 시각)
  'lib/services/ads_service.dart': ['광고를 보여 줄 시점'],
  // iap_ads_removed — 광고 제거 구매 여부
  'lib/services/iap_service.dart': ['광고 제거', '구매'],
};

final _prefsWrite = RegExp(r'\.set(String|Int|Bool|Double|StringList)\(');

String _policy() => File(_policyPath).readAsStringSync();

/// `## <prefix>` 제목부터 다음 `## ` 제목 앞까지.
String _section(String doc, String prefix) {
  final lines = doc.split('\n');
  final start = lines.indexWhere((l) => l.startsWith('## $prefix'));
  expect(start, isNot(-1), reason: '방침에 「## $prefix」 절이 없다');
  final rest = lines.sublist(start + 1);
  final end = rest.indexWhere((l) => l.startsWith('## '));
  return (end == -1 ? rest : rest.sublist(0, end)).join('\n');
}

List<String> _filesWritingPrefs() {
  final files =
      Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .where((f) => _prefsWrite.hasMatch(f.readAsStringSync()))
          .map((f) => f.path.replaceAll(r'\', '/'))
          .toList()
        ..sort();
  return files;
}

void main() {
  test('방침 2절: 코드가 저장하지 않는 금액·인원수를 저장한다고 적지 않는다', () {
    // 계산기 화면은 기기 저장소를 쓰지 않는다.
    final calculator = File(
      'lib/screens/calculator_screen.dart',
    ).readAsStringSync();
    expect(calculator.contains('SharedPreferences'), isFalse);

    final stored = _section(_policy(), '2.');
    expect(stored, isNot(contains('금액')));
    expect(stored, isNot(contains('인원수')));
  });

  test('방침 2절: 코드가 기기에 저장하는 것을 빠짐없이 적는다', () {
    expect(
      _filesWritingPrefs(),
      equals(_storageFacts.keys.toList()..sort()),
      reason: 'lib/ 의 기기 저장 코드가 바뀌었다. 방침 2절과 _storageFacts 를 함께 고친다.',
    );

    final stored = _section(_policy(), '2.');
    for (final entry in _storageFacts.entries) {
      for (final words in entry.value) {
        expect(
          stored,
          contains(words),
          reason: '${entry.key} 의 저장을 방침 2절이 「$words」로 적어야 한다',
        );
      }
    }

    // 코드로 확인한 약속: 서버 전송 없음 · 공유할 때만 계좌 포함 · 앱 삭제 시 함께 삭제.
    expect(stored, contains('서버로 전송되거나'));
    expect(stored, contains("'공유하기'로 보낼 때만"));
    expect(stored, contains('앱을 삭제하면'));
  });

  test('방침 3 광고 · 4 인앱결제 절은 그대로 있다', () {
    final doc = _policy();
    final headings = doc.split('\n').where((l) => l.startsWith('## ')).toList();
    expect(headings, [
      '## 1. 수집하지 않는 정보',
      '## 2. 기기에만 저장되는 정보',
      '## 3. 광고',
      '## 4. 인앱결제',
      '## 5. 문의',
    ]);

    final ads = _section(doc, '3.');
    expect(ads, contains('Google AdMob'));
    expect(ads, contains('https://policies.google.com/privacy'));
    expect(ads, contains("'광고 제거'를 구매하면"));

    final iap = _section(doc, '4.');
    expect(iap, contains('비소모성 인앱결제'));
    expect(iap, contains('App Store / Google Play'));
    expect(iap, contains('결제 수단 정보를 수집하거나 저장하지 않습니다'));
  });
}
