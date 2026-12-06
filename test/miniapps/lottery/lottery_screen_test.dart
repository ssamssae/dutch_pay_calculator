import 'dart:math';

import 'package:dutch_pay_calculator/miniapps/lottery/lottery_controller.dart';
import 'package:dutch_pay_calculator/miniapps/lottery/lottery_screen.dart';
import 'package:dutch_pay_calculator/services/ads_service.dart';
import 'package:dutch_pay_calculator/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/layout_devices.dart';

Future<LotteryController> _controller({Random? random}) async {
  SharedPreferences.setMockInitialValues({});
  return LotteryController(
    await SharedPreferences.getInstance(),
    random: random ?? Random(7),
  );
}

Widget _app(LotteryController controller) {
  return MaterialApp(
    theme: AppTheme.light,
    debugShowCheckedModeBanner: false,
    home: LotteryScreen(controller: controller),
  );
}

/// 첫 화면의 「열기」 버튼으로 [LotteryScreen] 을 띄운다.
Widget _launcher(LotteryController controller) {
  return MaterialApp(
    theme: AppTheme.light,
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => LotteryScreen(controller: controller),
              ),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    ),
  );
}

String _buttonLabel(WidgetTester tester) {
  return tester
      .widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('shuffle')),
          matching: find.byType(Text),
        ),
      )
      .data!;
}

String _count(WidgetTester tester, String id) {
  return tester.widget<Text>(find.byKey(ValueKey('count-$id'))).data!;
}

Color _ticketColor(WidgetTester tester, int index) {
  return tester.widget<Material>(find.byKey(ValueKey('ticket-$index'))).color!;
}

void main() {
  setUp(mockAdsChannel);

  Future<void> pumpScreen(
    WidgetTester tester,
    LotteryController controller,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();
  }

  testWidgets('섞기 → 카드 4장, 누르면 당첨/꽝, 상태 글', (tester) async {
    final log = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      log.add(call);
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final controller = await _controller();
    addTearDown(controller.dispose);
    await pumpScreen(tester, controller);

    expect(find.text('제비뽑기'), findsOneWidget);
    expect(find.text('당첨 제비를 하나씩 뽑아요'), findsOneWidget);
    expect(_count(tester, 'total'), '4장');
    expect(_count(tester, 'winners'), '당첨 1장');
    expect(_buttonLabel(tester), '섞기');
    expect(find.byKey(const ValueKey('ticket-0')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('lottery-status'))).data,
      '남은 제비 4장 · 남은 당첨 1장',
    );

    await tester.tap(find.byKey(const ValueKey('shuffle')));
    await tester.pump();

    expect(controller.board, isNotNull);
    expect(controller.board, hasLength(4));
    for (var i = 0; i < 4; i++) {
      expect(find.byKey(ValueKey('ticket-$i')), findsOneWidget);
      expect(_ticketColor(tester, i), TossColors.accentSoft);
      expect(
        find.descendant(
          of: find.byKey(ValueKey('ticket-$i')),
          matching: find.text('제비'),
        ),
        findsOneWidget,
      );
    }
    expect(find.byKey(const ValueKey('ticket-4')), findsNothing);

    final win = controller.board![0];
    await tester.tap(find.byKey(const ValueKey('ticket-0')));
    await tester.pump();

    final face = win ? '당첨' : '꽝';
    final ticket = find.byKey(const ValueKey('ticket-0'));
    expect(
      find.descendant(of: ticket, matching: find.text(face)),
      findsOneWidget,
    );
    expect(
      _ticketColor(tester, 0),
      win ? TossColors.accent : TossColors.surfaceElevated,
    );
    expect(
      tester
          .widget<Text>(find.descendant(of: ticket, matching: find.text(face)))
          .style!
          .color,
      win ? Colors.white : TossColors.textFaint,
    );
    expect(controller.revealed, {0});
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('lottery-status'))).data,
      '남은 제비 3장 · 남은 당첨 ${win ? 0 : 1}장',
    );

    final haptics = log.where(
      (call) =>
          call.method == 'HapticFeedback.vibrate' &&
          call.arguments == 'HapticFeedbackType.mediumImpact',
    );
    expect(haptics, hasLength(1));

    await tester.tap(ticket);
    await tester.pump();
    expect(controller.revealed, {0});
    expect(haptics, hasLength(1));
  });

  testWidgets('섞은 뒤 버튼 = 다시 섞기', (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    await pumpScreen(tester, controller);

    expect(_buttonLabel(tester), '섞기');

    await tester.tap(find.byKey(const ValueKey('shuffle')));
    await tester.pump();

    expect(_buttonLabel(tester), '다시 섞기');
    expect(find.byKey(const ValueKey('ticket-3')), findsOneWidget);
  });

  testWidgets('섞기를 빠르게 두 번 눌러도 한 번만 섞는다', (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));

    var notified = 0;
    controller.addListener(() => notified++);
    await tester.tap(find.byKey(const ValueKey('shuffle')));
    await tester.tap(find.byKey(const ValueKey('shuffle')));
    await tester.pump();
    expect(notified, 1);

    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('shuffle')));
    await tester.pump();
    expect(notified, 2);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('나갔다 와도 판이 남는다', (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_launcher(controller));

    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shuffle')));
    await tester.pumpAndSettle();
    final board = controller.board;
    expect(board, isNotNull);

    await tester.tap(find.byKey(const ValueKey('ticket-1')));
    await tester.pumpAndSettle();
    final face = board![1] ? '당첨' : '꽝';
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('ticket-1')),
        matching: find.text(face),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('뒤로'));
    await tester.pumpAndSettle();
    expect(find.byType(LotteryScreen), findsNothing);

    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(controller.board, same(board));
    expect(controller.revealed, {1});
    expect(_buttonLabel(tester), '다시 섞기');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('ticket-1')),
        matching: find.text(face),
      ),
      findsOneWidget,
    );
    expect(_ticketColor(tester, 0), TossColors.accentSoft);
    expect(find.byKey(const ValueKey('ticket-3')), findsOneWidget);
  });

  for (final device in kLayoutDevices) {
    testWidgets('20장 넘치지 않는다 ${device.name}', (tester) async {
      final controller = await _controller();
      addTearDown(controller.dispose);
      controller.setTotal(20);
      controller.setWinners(7);
      controller.shuffle();

      await pumpOnDevice(tester, device, _app(controller));

      expect(find.text('제비뽑기'), findsOneWidget);
      expect(find.text('당첨 제비를 하나씩 뽑아요'), findsOneWidget);
      expect(find.byType(AdaptiveBanner), findsOneWidget);
      expect(
        tester.getRect(find.byType(AdaptiveBanner)).bottom,
        lessThanOrEqualTo(
          tester.getRect(find.byKey(const ValueKey('shuffle'))).top,
        ),
      );
      expect(tester.takeException(), isNull);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('ticket-19')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ticket-19')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('당첨을 열면 축하 창과 꽃가루, 꽝은 창이 없다', (tester) async {
    final log = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      log.add(call);
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final controller = await _controller();
    addTearDown(controller.dispose);
    await pumpScreen(tester, controller);
    await tester.tap(find.byKey(const ValueKey('shuffle')));
    await tester.pump();

    final board = controller.board!;
    final lose = board.indexOf(false);
    final win = board.indexOf(true);

    await tester.tap(find.byKey(ValueKey('ticket-$lose')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lottery-celebration')), findsNothing);
    expect(find.text('축하합니다!'), findsNothing);

    await tester.tap(find.byKey(ValueKey('ticket-$win')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('lottery-celebration')), findsOneWidget);
    expect(find.text('축하합니다!'), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('lottery-celebration-label')))
          .data,
      '당첨',
    );
    expect(find.byKey(const ValueKey('lottery-confetti')), findsOneWidget);
    final heavy = log.where(
      (call) =>
          call.method == 'HapticFeedback.vibrate' &&
          call.arguments == 'HapticFeedbackType.heavyImpact',
    );
    expect(heavy, hasLength(1));

    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('lottery-celebration-ok')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lottery-celebration')), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(ValueKey('ticket-$win')),
        matching: find.text('당첨'),
      ),
      findsOneWidget,
    );

    // 이미 연 당첨 제비를 다시 눌러도 창이 또 뜨지 않는다.
    await tester.tap(find.byKey(ValueKey('ticket-$win')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lottery-celebration')), findsNothing);
    expect(heavy, hasLength(1));
  });

  testWidgets('직접 쓰기: 12호차·14호차를 적고 누르면 그 결과가 뜬다', (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    await pumpScreen(tester, controller);

    expect(find.byKey(const ValueKey('lottery-custom-card')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('lottery-mode-custom')));
    await tester.pump();

    expect(controller.mode, LotteryMode.custom);
    expect(find.text('적은 결과를 하나씩 뽑아요'), findsOneWidget);
    expect(find.byKey(const ValueKey('lottery-custom-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('count-total')), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('lottery-item-0')),
      '12호차',
    );
    await tester.enterText(
      find.byKey(const ValueKey('lottery-item-1')),
      '14호차',
    );
    await tester.pump();
    expect(controller.itemLabels, ['12호차', '14호차']);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('lottery-status'))).data,
      '남은 제비 2장',
    );

    await tester.tap(find.byKey(const ValueKey('shuffle')));
    await tester.pump();
    final faces = controller.faces!;
    expect(List.of(faces)..sort(), ['12호차', '14호차']);
    expect(find.byKey(const ValueKey('ticket-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('ticket-2')), findsNothing);

    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(ValueKey('ticket-$i')));
      await tester.pumpAndSettle();
      expect(find.text('뽑혔어요!'), findsOneWidget);
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('lottery-celebration-label')),
            )
            .data,
        faces[i],
      );
      await tester.tap(find.byKey(const ValueKey('lottery-celebration-ok')));
      await tester.pumpAndSettle();
      expect(find.text('뽑혔어요!'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(ValueKey('ticket-$i')),
          matching: find.text(faces[i]),
        ),
        findsOneWidget,
      );
    }
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('lottery-status'))).data,
      '남은 제비 0장',
    );
  });

  testWidgets('직접 쓰기: 꽝 아닌 제비를 열면 「뽑혔어요!」, 「축하합니다!」는 없다', (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    controller.setMode(LotteryMode.custom);
    controller.renameItem(0, '설거지');
    controller.renameItem(1, LotteryController.loseFace);
    controller.shuffle();
    await pumpScreen(tester, controller);

    final picked = controller.faces!.indexOf('설거지');
    await tester.tap(find.byKey(ValueKey('ticket-$picked')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('lottery-celebration')), findsOneWidget);
    expect(find.text('뽑혔어요!'), findsOneWidget);
    expect(find.text('축하합니다!'), findsNothing);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('lottery-celebration-label')))
          .data,
      '설거지',
    );
  });

  testWidgets('당첨·꽝: 당첨 제비를 열면 「축하합니다!」, 「뽑혔어요!」는 없다', (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    controller.shuffle();
    await pumpScreen(tester, controller);

    expect(controller.mode, LotteryMode.winLose);
    final win = controller.board!.indexOf(true);
    await tester.tap(find.byKey(ValueKey('ticket-$win')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('lottery-celebration')), findsOneWidget);
    expect(find.text('축하합니다!'), findsOneWidget);
    expect(find.text('뽑혔어요!'), findsNothing);
  });

  testWidgets('창 밖을 눌러도 축하 창이 닫힌다', (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    controller.setMode(LotteryMode.custom);
    controller.renameItem(0, '12호차');
    controller.renameItem(1, '14호차');
    controller.shuffle();
    await pumpScreen(tester, controller);

    await tester.tap(find.byKey(const ValueKey('ticket-0')));
    await tester.pumpAndSettle();
    expect(find.text('뽑혔어요!'), findsOneWidget);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('뽑혔어요!'), findsNothing);
  });

  testWidgets('줄 추가·장수·지우기, 1장뿐이면 섞기가 꺼진다', (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    controller.setMode(LotteryMode.custom);
    await pumpScreen(tester, controller);

    expect(find.text('결과 2장'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('lottery-add-item')));
    await tester.pump();
    expect(find.byKey(const ValueKey('lottery-item-2')), findsOneWidget);
    expect(find.text('결과 3장'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('plus-item-0')));
    await tester.pump();
    expect(_count(tester, 'item-0'), '×2');
    expect(find.text('결과 4장'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('lottery-item-1')),
      '14호차',
    );
    await tester.tap(find.byKey(const ValueKey('lottery-remove-item-0')));
    await tester.pump();
    expect(controller.items.map((item) => item.label), ['14호차', '']);
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: find.byKey(const ValueKey('lottery-item-0')),
              matching: find.byType(EditableText),
            ),
          )
          .controller
          .text,
      '14호차',
    );

    await tester.tap(find.byKey(const ValueKey('lottery-remove-item-1')));
    await tester.pump();
    expect(controller.items, hasLength(1));
    expect(
      tester
          .widget<IconButton>(
            find.byKey(const ValueKey('lottery-remove-item-0')),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('lottery-status'))).data,
      '결과를 2장 이상 적어 주세요',
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('shuffle')))
          .onPressed,
      isNull,
    );

    await tester.tap(find.byKey(const ValueKey('plus-item-0')));
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('shuffle')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('움직임 줄이기를 켜면 꽃가루 없이 창만 뜬다', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    final controller = await _controller();
    addTearDown(controller.dispose);
    controller.setMode(LotteryMode.custom);
    controller.shuffle();
    await pumpScreen(tester, controller);

    await tester.tap(find.byKey(const ValueKey('ticket-0')));
    await tester.pumpAndSettle();
    expect(find.text('뽑혔어요!'), findsOneWidget);
    expect(find.byKey(const ValueKey('lottery-confetti')), findsNothing);
  });

  for (final device in kLayoutDevices) {
    testWidgets('직접 쓰기 20장·긴 글·축하 창 넘치지 않는다 ${device.name}', (tester) async {
      final controller = await _controller();
      addTearDown(controller.dispose);
      controller.setMode(LotteryMode.custom);
      controller.renameItem(0, '가나다라마바사아자차');
      controller.renameItem(1, 'ABCDEFGHIJ');
      controller.setItemCount(0, 19);
      controller.shuffle();

      await pumpOnDevice(tester, device, _app(controller));
      expect(find.byKey(const ValueKey('lottery-custom-card')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('ticket-19')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ticket-19')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('뽑혔어요!'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey('lottery-celebration-ok')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('ticket-19')),
          matching: find.text(controller.faces![19]),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
