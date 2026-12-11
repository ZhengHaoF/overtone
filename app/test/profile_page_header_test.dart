import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:overtone/features/player/player_controller.dart';
import 'package:overtone/features/profile/profile_page.dart';

import 'fakes/fake_audio_player.dart';

/// 「我的」页现行结构（10ad10c 起「歌单 / 设置」页签已移除）：
/// AppBar 居中标题 + 右上角齿轮（唯一设置入口），
/// 身份卡、统计卡、歌单全排在同一条滚动里，页内不再复制设置项。
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pumpProfile(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        playerControllerProvider.overrideWith(
          () => PlayerController(engine: FakeAudioPlayer()),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: ProfilePage())),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('页头：居中标题「我的」+ 右上角齿轮入口，不再有页签栏', (tester) async {
    await pumpProfile(tester);

    // 标题在 AppBar 里居中（AppBarTheme.centerTitle），与「探索发现」一致。
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('我的')),
      findsOneWidget,
    );
    // 齿轮是「设置」的唯一入口（tooltip = 设置）。
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byTooltip('设置'),
      ),
      findsOneWidget,
    );
    // 回归守护：页签栏已明确移除，不许复活。
    expect(find.byType(TabBar), findsNothing);
  });

  testWidgets('歌单直接铺在页内：无需切页签即可见，页内不复制设置项', (tester) async {
    await pumpProfile(tester);

    // 「我的歌单」节标题直接可见（单层滚动，页签没了）。
    expect(find.text('我的歌单'), findsOneWidget);
    // 设置内容统一进 /settings，本页不再出现这些快捷项。
    expect(find.text('更多设置'), findsNothing);
    expect(find.text('关于'), findsNothing);
  });

  testWidgets('身份卡常驻：统计（最近播放 / 歌单数）直接渲染在页内', (tester) async {
    await pumpProfile(tester);

    // 统计卡不再依赖页签切换，进来就能看到。
    expect(find.text('最近播放'), findsOneWidget);
    // 「歌单」统计 label 是AppBar 之外的 _Stat（与「我的歌单」节标题同名不同位）。
    expect(find.text('歌单'), findsWidgets);
  });
}
