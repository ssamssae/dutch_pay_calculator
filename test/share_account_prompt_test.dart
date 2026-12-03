import 'package:dutch_pay_calculator/screens/calculator_screen.dart';
import 'package:dutch_pay_calculator/screens/settings_screen.dart';
import 'package:dutch_pay_calculator/services/account_service.dart';
import 'package:dutch_pay_calculator/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 공유 전 계좌 창 (T-261203-144).
/// 예전: 「취소」를 눌러도 공유가 진행됐고, 계좌가 없으면 공유할 때마다 창이 다시 떴다.
/// 지금: 「계좌 없이 공유」로 바로 공유하고 다음부터 묻지 않는다. 창을 닫으면 공유하지 않는다.
const _shareChannel = MethodChannel('dev.fluttercommunity.plus/share');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> shares;

  Future<void> setUpStore(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    await AccountService.init();
  }

  setUp(() async {
    await setUpStore({});
    PackageInfo.setMockInitialValues(
      appName: 'dutch_pay_calculator',
      packageName: 'com.daejongkang.dutchpay',
      version: '9.9.9',
      buildNumber: '1',
      buildSignature: '',
    );
    shares = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_shareChannel, (call) async {
          shares.add(call);
          return 'dev.fluttercommunity.plus/share/unavailable';
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_shareChannel, null);
  });

  Future<void> pumpWithAmount(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const CalculatorScreen()),
    );
    for (final k in ['1', '0', '0', '0', '0']) {
      await tester.tap(find.text(k));
      await tester.pump();
    }
  }

  Future<void> tapShare(WidgetTester tester) async {
    await tester.tap(find.text('카톡으로 공유'));
    await tester.pumpAndSettle();
  }

  String sharedText(int i) =>
      (shares[i].arguments as Map<Object?, Object?>)['text']! as String;

  testWidgets('계좌가 없으면 「계좌 없이 공유」로 바로 공유하고 다음부터 묻지 않는다', (tester) async {
    await pumpWithAmount(tester);

    await tapShare(tester);
    expect(find.text('계좌 없이 공유'), findsOneWidget);
    expect(find.text('저장하고 공유'), findsOneWidget);
    expect(find.text('취소'), findsNothing);
    expect(shares, isEmpty);

    await tester.tap(find.text('계좌 없이 공유'));
    await tester.pumpAndSettle();
    expect(shares, hasLength(1));
    expect(sharedText(0), isNot(contains('입금 계좌')));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('share_account_prompt_skipped'), isTrue);

    // 두 번째 공유는 창 없이 바로 간다.
    await tapShare(tester);
    expect(find.text('계좌 없이 공유'), findsNothing);
    expect(shares, hasLength(2));
  });

  testWidgets('창 밖을 눌러 닫으면 공유하지 않고, 다음 공유에서 다시 묻는다', (tester) async {
    await pumpWithAmount(tester);

    await tapShare(tester);
    expect(find.text('계좌 없이 공유'), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();

    expect(find.text('계좌 없이 공유'), findsNothing);
    expect(shares, isEmpty);
    expect(AccountService.sharePromptSkipped, isFalse);

    await tapShare(tester);
    expect(find.text('계좌 없이 공유'), findsOneWidget);
  });

  testWidgets('계좌를 적고 「저장하고 공유」를 누르면 계좌가 붙어 공유된다', (tester) async {
    await pumpWithAmount(tester);

    await tapShare(tester);
    await tester.enterText(find.byType(TextField), '카카오뱅크 3333-01-1234567');
    await tester.tap(find.text('저장하고 공유'));
    await tester.pumpAndSettle();

    expect(shares, hasLength(1));
    expect(sharedText(0), endsWith('입금 계좌: 카카오뱅크 3333-01-1234567'));
    expect(AccountService.account.value, '카카오뱅크 3333-01-1234567');
  });

  testWidgets('빈 칸으로 「저장하고 공유」는 계좌 없이 공유와 같다', (tester) async {
    await pumpWithAmount(tester);

    await tapShare(tester);
    await tester.tap(find.text('저장하고 공유'));
    await tester.pumpAndSettle();

    expect(shares, hasLength(1));
    expect(AccountService.sharePromptSkipped, isTrue);
  });

  testWidgets('건너뛴 기록은 앱을 다시 켜도 남는다', (tester) async {
    await setUpStore({'share_account_prompt_skipped': true});
    await pumpWithAmount(tester);

    await tapShare(tester);
    expect(find.text('계좌 없이 공유'), findsNothing);
    expect(shares, hasLength(1));
  });

  testWidgets('설정의 계좌 창은 그대로 「취소」·「저장」이다', (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const SettingsScreen()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('입금 계좌번호'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextButton, '취소'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '저장'), findsOneWidget);
    expect(find.text('계좌 없이 공유'), findsNothing);

    await tester.tap(find.widgetWithText(TextButton, '취소'));
    await tester.pumpAndSettle();
    expect(AccountService.sharePromptSkipped, isFalse);
  });
}
