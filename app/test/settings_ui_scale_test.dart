import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/features/settings/settings_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ProviderContainer> restored(Map<String, Object> prefs) async {
    SharedPreferences.setMockInitialValues(prefs);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(settingsControllerProvider.notifier).ensureRestored();
    return container;
  }

  int scale(ProviderContainer c) =>
      c.read(settingsControllerProvider).uiScalePercent;

  SettingsController ctrl(ProviderContainer c) =>
      c.read(settingsControllerProvider.notifier);

  test('默认界面缩放 100%（桌面不缩放）', () async {
    final c = await restored({});
    expect(scale(c), 100);
    expect(kUiScalePercentDefault, 100);
  });

  test('读取已保存缩放', () async {
    final c = await restored({'settings.uiScalePercent': 125});
    expect(scale(c), 125);
  });

  test('脏数据 / 越界回落默认值，而不是夹到边界', () async {
    // 夹到边界会把用户困在 200%，这里选择整体忽略脏值。
    for (final raw in <Object>[0, 79, 500]) {
      final c = await restored({'settings.uiScalePercent': raw});
      expect(scale(c), kUiScalePercentDefault, reason: 'raw=$raw');
    }
    // 存成字符串（旧版本 _save 所有值都按字符串写）同样视为缺失。
    final c = await restored({'settings.uiScalePercent': '125'});
    expect(scale(c), kUiScalePercentDefault);
  });

  test('setUiScalePercent 夹到 80..200 并落盘为整数', () async {
    final c = await restored({});
    await ctrl(c).setUiScalePercent(150);
    expect(scale(c), 150);

    await ctrl(c).setUiScalePercent(999);
    expect(scale(c), 200);
    await ctrl(c).setUiScalePercent(1);
    expect(scale(c), 80);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('settings.uiScalePercent'), 80);
  });
}