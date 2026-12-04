import 'package:dutch_pay_calculator/screens/calculator_screen.dart';
import 'package:dutch_pay_calculator/services/account_service.dart';
import 'package:dutch_pay_calculator/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 아이패드 공유 (T-261204-028).
/// 예전: 공유 창 위치(sharePositionOrigin)를 넘기지 않았다. share_plus 13.1.0 은
/// 아이패드에서 위치가 없으면 공유 창을 띄우지 않고 오류를 돌려준다
/// (FPPSharePlusPlugin.m 「sharePositionOrigin: argument must be set」).
/// 그래서 아이패드에서 「카톡으로 공유」를 누르면 「공유에 실패했습니다.」만 떴다.
/// 지금: 「카톡으로 공유」 단추 자리를 공유 창 위치로 넘긴다.
const _shareChannel = MethodChannel('dev.fluttercommunity.plus/share');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> shares;

  setUp(() async {
    // 계좌가 이미 있어 계좌 창 없이 바로 공유한다.
    SharedPreferences.setMockInitialValues({
      'share_account': '토스뱅크 1000-0000-0000',
    });
    await AccountService.init();
    shares = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_shareChannel, (call) async {
          shares.add(call);
          return 'dev.fluttercommunity.plus/share/success';
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_shareChannel, null);
  });

  testWidgets('공유할 때 「카톡으로 공유」 단추 자리를 공유 창 위치로 넘긴다', (tester) async {
    // 아이패드 크기 (11인치, 논리 834×1194).
    tester.view.physicalSize = const Size(1668, 2388);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const CalculatorScreen()),
    );
    for (final k in ['3', '0', '0', '0', '0']) {
      await tester.tap(find.text(k));
      await tester.pump();
    }

    final button = find.widgetWithText(ElevatedButton, '카톡으로 공유');
    final expected = tester.getRect(button);

    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(shares, hasLength(1));
    final args = shares.single.arguments as Map<Object?, Object?>;
    expect(args['text'], contains('1인당: 15,000원'));
    expect(args['originWidth'], greaterThan(0));
    expect(args['originHeight'], greaterThan(0));
    final origin = Rect.fromLTWH(
      args['originX']! as double,
      args['originY']! as double,
      args['originWidth']! as double,
      args['originHeight']! as double,
    );
    // 단추 자리 안에 있어야 공유 창 화살표가 단추를 가리킨다.
    expect(expected.contains(origin.center), isTrue);
    final screen = Offset.zero & tester.view.physicalSize / 2;
    expect(screen.contains(origin.topLeft), isTrue);
    expect(screen.contains(origin.bottomRight), isTrue);
    expect(find.text('공유에 실패했습니다.'), findsNothing);
  });
}
