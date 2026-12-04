import 'dart:io';
import 'dart:ui' as ui;

import 'package:dutch_pay_calculator/main.dart';
import 'package:dutch_pay_calculator/screens/main_shell.dart';
import 'package:dutch_pay_calculator/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 켤 때 보이는 그림이 지금 앱 아이콘 「나」와 이어지는지 지킨다 (T-261204-101).
///
/// 순서: 기기 시작 그림(iOS LaunchScreen·안드로이드 launch_background) →
/// 앱 안 시작 화면(SplashScreen, 1.5초 + 0.5초 흐려짐) → 홈.
/// 아이콘만 바꾸고 iOS 시작 그림에 옛 주황 「더치페이」 그림이 남았던 일을 다시 막는다.
const _logo = 'assets/images/app_logo.png';
const _launchDir = 'ios/Runner/Assets.xcassets/LaunchImage.imageset';
const _storyboard = 'ios/Runner/Base.lproj/LaunchScreen.storyboard';

Future<void> _loadPretendard() async {
  final loader = FontLoader(AppTheme.fontFamily);
  for (final w in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) {
    final bytes = File('assets/fonts/Pretendard-$w.otf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}

Future<ByteData> _rgba(String path, {int? size}) async {
  final codec = await ui.instantiateImageCodec(
    File(path).readAsBytesSync(),
    targetWidth: size,
    targetHeight: size,
  );
  final image = (await codec.getNextFrame()).image;
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  return data!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'dutch_pay_calculator',
      packageName: 'com.daejongkang.dutchpay',
      version: '9.9.9',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  testWidgets('앱 안 시작 화면: 「나」 아이콘(app_logo) 100pt 를 1.5초 보여 준 뒤 홈으로 넘어간다', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const SplashScreen()),
    );

    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as AssetImage).assetName, _logo);
    expect(tester.getSize(find.byType(Image)), const Size(100, 100));
    expect(find.text('나눠요'), findsOneWidget);

    // 새 화면은 밀어 넣는 첫 프레임에 무대 밖(offstage)으로 먼저 그려진다.
    final home = find.byType(MainShell, skipOffstage: false);
    await tester.pump(const Duration(milliseconds: 1499));
    expect(home, findsNothing, reason: '1.5초 전에는 시작 화면 그대로');

    await tester.pump(const Duration(milliseconds: 1));
    expect(home, findsOneWidget, reason: '1.5초에 홈으로 넘어가기 시작');
    await tester.pumpAndSettle(); // 0.5초 흐려짐이 끝나면 시작 화면이 빠진다.
    expect(find.byType(MainShell), findsOneWidget);
    expect(find.byType(SplashScreen), findsNothing);
  });

  testWidgets('iOS 시작 그림은 흰 바탕에서 앱 안 「나」 아이콘과 같은 자리·크기에 놓인다', (tester) async {
    await _loadPretendard();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const SplashScreen()),
    );
    final icon = tester.getRect(find.byType(Image));
    final screenCenterY = tester.view.physicalSize.height / 2;
    final iconAboveCenter = screenCenterY - icon.center.dy;

    final xml = File(_storyboard).readAsStringSync();
    expect(xml, contains('image="LaunchImage"'));
    expect(
      xml,
      contains('<image name="LaunchImage" width="100" height="100"/>'),
    );
    expect(icon.size, const Size(100, 100));
    expect(
      xml,
      contains(
        '<color key="backgroundColor" red="1" green="1" blue="1" alpha="1"',
      ),
      reason: '앱 안 시작 화면 바탕(TossColors.bgDeep)과 같은 흰색',
    );
    expect(TossColors.bgDeep, const Color(0xFFFFFFFF));
    expect(
      RegExp(
        r'firstAttribute="centerX" secondItem="Ze5-6b-2t3" '
        r'secondAttribute="centerX"',
      ).hasMatch(xml),
      isTrue,
    );
    final centerY = RegExp(
      r'firstAttribute="centerY" secondItem="Ze5-6b-2t3" '
      r'secondAttribute="centerY" constant="(-?[0-9.]+)"',
    ).firstMatch(xml);
    expect(centerY, isNotNull, reason: 'LaunchImage 세로 자리 줄이 있어야 한다');
    final storyboardAboveCenter = -double.parse(centerY!.group(1)!);
    expect(
      storyboardAboveCenter,
      closeTo(iconAboveCenter, 0.5),
      reason:
          '앱 안 시작 화면 아이콘이 가운데보다 ${iconAboveCenter}pt 위 — '
          'storyboard centerY constant 를 같이 고친다',
    );

    await tester.pump(const Duration(seconds: 2));
  });

  test('iOS LaunchImage 1x·2x·3x 는 지금 아이콘 「나」를 모서리 둥글게 줄인 그림이다', () async {
    for (final (name, px) in [
      ('LaunchImage.png', 100),
      ('LaunchImage@2x.png', 200),
      ('LaunchImage@3x.png', 300),
    ]) {
      final launch = await _rgba('$_launchDir/$name');
      expect(launch.lengthInBytes, px * px * 4, reason: '$name = ${px}px');
      final logo = await _rgba(_logo, size: px);

      // 모서리 바깥은 투명(둥근 모서리 반지름 24/100).
      expect(launch.getUint8(3), 0, reason: '$name 왼쪽 위 모서리는 투명');

      // 모서리를 뺀 안쪽 칸을 아이콘과 비교한다. 옛 주황 「더치페이」 그림이면 차이가 크다.
      var sum = 0;
      var n = 0;
      final inset = (px * 0.25).round();
      for (var y = inset; y < px - inset; y++) {
        for (var x = 0; x < px; x++) {
          final i = (y * px + x) * 4;
          for (var c = 0; c < 3; c++) {
            sum += (launch.getUint8(i + c) - logo.getUint8(i + c)).abs();
            n++;
          }
        }
      }
      expect(sum / n, lessThan(8), reason: '$name 이 app_logo.png 와 달라 보인다');
    }
  });

  test('안드로이드 시작 바탕은 흰색이고 없는 그림 파일을 가리키지 않는다', () {
    const res = 'android/app/src/main/res';
    for (final f in [
      '$res/drawable/launch_background.xml',
      '$res/drawable-v21/launch_background.xml',
    ]) {
      final live = File(
        f,
      ).readAsStringSync().replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
      expect(live, contains('@android:color/white'), reason: f);
      for (final m in RegExp(r'@(mipmap|drawable)/(\w+)').allMatches(live)) {
        final exists = Directory(res)
            .listSync()
            .whereType<Directory>()
            .where((d) => d.path.split('/').last.startsWith(m.group(1)!))
            .any(
              (d) => d.listSync().any(
                (e) => e.path.split('/').last.startsWith('${m.group(2)}.'),
              ),
            );
        expect(exists, isTrue, reason: '$f 이 없는 ${m.group(0)} 을 가리킨다');
      }
    }
  });
}
