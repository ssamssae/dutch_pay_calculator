import 'dart:io';

import 'package:dutch_pay_calculator/main.dart';
import 'package:dutch_pay_calculator/screens/settings_screen.dart';
import 'package:dutch_pay_calculator/services/account_service.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 폰 언어와 무관하게 시스템 글자(복사·붙여넣기·전체 선택·뒤로)가 한국어로 나오는지 본다.
/// 예전에는 언어 설정이 없어 Copy/Paste/Select all·Back 이 영어로 나왔다 (T-261203-144).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'share_account': '카카오뱅크 3333-01-1234567',
    });
    PackageInfo.setMockInitialValues(
      appName: 'dutch_pay_calculator',
      packageName: 'com.daejongkang.dutchpay',
      version: '9.9.9',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  testWidgets('앱 언어 = 한국어 고정, 시스템 글자도 한국어', (tester) async {
    await tester.pumpWidget(const DutchPayApp());

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.locale, const Locale('ko'));
    expect(app.supportedLocales, const [Locale('ko')]);
    expect(app.localizationsDelegates, appLocalizationsDelegates);

    final context = tester.element(find.byType(SplashScreen));
    expect(Localizations.localeOf(context), const Locale('ko'));
    final material = MaterialLocalizations.of(context);
    expect(material.copyButtonLabel, '복사');
    expect(material.pasteButtonLabel, '붙여넣기');
    expect(material.selectAllButtonLabel, '전체 선택');
    expect(material.backButtonTooltip, '뒤로');
    final cupertino = CupertinoLocalizations.of(context);
    expect(cupertino.copyButtonLabel, '복사');
    expect(cupertino.pasteButtonLabel, '붙여넣기');
    expect(cupertino.selectAllButtonLabel, '전체 선택');

    // 로딩 타이머(1.5초)와 전환(0.5초)을 끝내 대기 타이머를 남기지 않는다.
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('계좌번호 칸을 길게 누르면 메뉴가 한국어로 뜬다', (tester) async {
    await AccountService.init();
    await tester.pumpWidget(
      const MaterialApp(
        locale: appLocale,
        supportedLocales: [appLocale],
        localizationsDelegates: appLocalizationsDelegates,
        home: SettingsScreen(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('입금 계좌번호'));
    await tester.pumpAndSettle();
    await tester.longPress(find.byType(TextField));
    await tester.pumpAndSettle();

    expect(find.text('복사'), findsOneWidget);
    expect(find.text('전체 선택'), findsOneWidget);
    expect(find.text('Copy'), findsNothing);
    expect(find.text('Select all'), findsNothing);
  });

  testWidgets('기본 뒤로 단추 설명 = 뒤로', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: appLocale,
        supportedLocales: const [appLocale],
        localizationsDelegates: appLocalizationsDelegates,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    Scaffold(appBar: AppBar(title: const Text('사다리'))),
              ),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('뒤로'), findsOneWidget);
    expect(find.byTooltip('Back'), findsNothing);
  });

  test('iOS 기본 언어 = 한국어, 지원 언어에 한국어', () {
    final project = File(
      'ios/Runner.xcodeproj/project.pbxproj',
    ).readAsStringSync();
    expect(project, contains('developmentRegion = ko;'));
    expect(
      RegExp(r'knownRegions = \([^)]*\bko,').hasMatch(project),
      isTrue,
      reason: 'knownRegions 에 ko',
    );

    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(
      RegExp(
        r'<key>CFBundleLocalizations</key>\s*<array>\s*<string>ko</string>\s*</array>',
      ).hasMatch(plist),
      isTrue,
      reason: 'CFBundleLocalizations = [ko]',
    );
  });
}
