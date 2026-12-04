// T-261204-028 — 사다리 결과 화면에 「돌아가기」 단추는 하나만 둔다.
//
// ■왜
//   점검 기준 [9] 같은 단추 두 개 금지. 사다리 결과 화면 위 뒤로 단추와
//   아래 「처음으로」 단추가 둘 다 설정 화면으로 돌아가는 같은 동작이었다
//   (lib/screens/ladder_screen.dart 의 AppBar 와 Navigator.pop 단추).
//
// ■무엇을 지키나
//   (a) 결과 화면에 「처음으로」 단추가 없다
//   (b) 위 뒤로 단추 하나로 설정 화면에 돌아간다
//   (c) 남은 단추(모두 보기·다시 섞기·결과 복사)는 그대로 있다
import 'package:dutch_pay_calculator/ladder/ladder_setup.dart';
import 'package:dutch_pay_calculator/ladder/ladder_setup_store.dart';
import 'package:dutch_pay_calculator/screens/ladder_screen.dart';
import 'package:dutch_pay_calculator/screens/ladder_setup_screen.dart';
import 'package:dutch_pay_calculator/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('결과 화면은 위 뒤로 단추 하나로만 설정 화면에 돌아간다', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = LadderSetupStore(await SharedPreferences.getInstance());
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: LadderSetupScreen(
          store: store,
          initialSetup: LadderSetup.initial(),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('start')));
    await tester.pumpAndSettle();
    expect(find.byType(LadderScreen), findsOneWidget);

    // (a) 같은 동작 단추 「처음으로」가 없다.
    expect(find.text('처음으로'), findsNothing);
    expect(find.byKey(const ValueKey('home')), findsNothing);

    // (c) 다른 단추는 그대로다.
    expect(find.byKey(const ValueKey('reveal-all')), findsOneWidget);
    expect(find.byKey(const ValueKey('reshuffle')), findsOneWidget);
    expect(find.byKey(const ValueKey('copy')), findsOneWidget);

    // (b) 위 뒤로 단추는 하나이고, 누르면 설정 화면으로 돌아간다.
    final back = find.byType(BackButton);
    expect(back, findsOneWidget);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.byType(LadderScreen), findsNothing);
    expect(find.byType(LadderSetupScreen), findsOneWidget);
  });
}
