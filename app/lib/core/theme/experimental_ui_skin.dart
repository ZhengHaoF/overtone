import 'package:overtone/l10n/l10n.dart';

/// 全站实验性 UI 皮肤类型。
///
/// 液态玻璃（`glass`）已从皮肤列表下线：它只作为 `lib/features/ui_demo/
/// liquid_glass_demo_page.dart` 的材质示范页存在，不再参与全站换肤。
enum ExperimentalUiSkin {
  off,
  swiss,
  magi,
  evaBlue;

  String get label => switch (this) {
    off => l10n.moRen,
    swiss => l10n.ruiShiGuoJiPaiBan,
    magi => l10n.evaHong,
    evaBlue => l10n.evaLan,
  };

  String get desc => switch (this) {
    off => l10n.biaoZhunShenQianZiShiYingYangShi,
    swiss => l10n.zhiBaiMoHeiWuChenXianPaiBanXuanZhongHouQuanZhanQ,
    magi => l10n.evaZhanShuChaoSuanHongHeiZhongDuanMingRiXiangAnS,
    evaBlue => l10n.evaLingHaoJiCiBaiBingLanLingBoLiLiangSeDangAnJie,
  };

  /// EVA 家族（红/蓝）共用同一套版式与组件，只换调色板。
  bool get isEva => this == ExperimentalUiSkin.magi || this == evaBlue;

  /// 是否走「档案终端」那套硬边皮肤（瑞士排版与 EVA 家族）。
  bool get isArchiveStyle => this != ExperimentalUiSkin.off;

  static ExperimentalUiSkin fromWire(String? wire) {
    if (wire == null || wire.isEmpty) return ExperimentalUiSkin.off;
    for (final skin in ExperimentalUiSkin.values) {
      if (skin.name == wire) return skin;
    }
    if (wire == 'default') return ExperimentalUiSkin.off;
    // 已下线的皮肤（历史值 'glass'、'skeuo' 等）一律回落到默认皮肤。
    return ExperimentalUiSkin.off;
  }
}
