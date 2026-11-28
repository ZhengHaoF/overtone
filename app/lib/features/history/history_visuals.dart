import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../shared/widgets/cover_box.dart';

/// 听歌统计的视觉组件（第二刀）：
/// - [MusicClockWidget]：24 小时音乐时钟——24 根辐条按小时足迹由中心向外
///   生长（条长 `0.16 + 0.84×ratio`，对齐 EchoMusic/Next 的 HistoryStatsBar），
///   中心显示峰值时刻，四方位刻度 00/06/12/18。
/// - [VinylScene]：最常听专辑的黑胶插画——唱片 + 4 道纹路 + 主色芯，
///   封面左移叠在唱片上、微倾 -8°（对齐 EchoMusic album-card 的视觉语义）。
///
/// 只负责绘制；文案/本地化由调用方（history_page）传入。

/// 无数据辐条的灰度（对齐 EchoMusic barTint 12% 文字色）。
const double _kMutedBarAlpha = 0.12;

/// 辐条底噪比例 + 数据比例的系数（对齐 Next：.16 + .84×ratio）。
double _barRatio(double ratio) => 0.16 + 0.84 * ratio;

/// 24 小时音乐时钟。
///
/// [hourCounts24] 长度必须为 24；[peakLabel] 中心展示的峰值文案（如 `22:00`，
/// 调用方生成，无数据传 `—`）；[caption] 峰值下方的小字说明。
class MusicClockWidget extends StatelessWidget {
  const MusicClockWidget({
    super.key,
    required this.hourCounts24,
    required this.peakLabel,
    required this.caption,
    required this.primary,
    required this.muted,
    required this.captionColor,
    this.diameter = 244,
  });

  final List<int> hourCounts24;

  final String peakLabel;
  final String caption;

  /// 有足迹小时的辐条色（主题主色）。
  final Color primary;

  /// 无足迹小时的辐条色（调用方给 textSecondary，painter 内降透明度）。
  final Color muted;

  /// 中心说明文字色。
  final Color captionColor;

  final double diameter;

  @override
  Widget build(BuildContext context) {
    final maxCount = hourCounts24.fold<int>(1, (a, b) => a > b ? a : b);
    return SizedBox(
      width: diameter,
      height: diameter,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _ClockDialPainter(
                hourCounts24: hourCounts24,
                maxCount: maxCount,
                primary: primary,
                muted: muted,
              ),
            ),
          ),
          // 四方位刻度：00 顶 / 06 右 / 12 底 / 18 左。
          Align(
            alignment: Alignment.topCenter,
            child: _mark('00', captionColor),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: _mark('06', captionColor),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: _mark('12', captionColor),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: _mark('18', captionColor),
          ),
          // 中心：耳机 + 峰值时刻 + 说明。
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.headphones_rounded, size: 23, color: primary),
                const SizedBox(height: 4),
                Text(
                  peakLabel,
                  style: TextStyle(
                    fontSize: diameter * 0.1,
                    fontWeight: FontWeight.w600,
                    color: primary,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  caption,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w400,
                    color: captionColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _mark(String text, Color color) => Padding(
    padding: const EdgeInsets.all(4),
    child: Text(
      text,
      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: color),
    ),
  );
}

/// 表盘辐条 painter：0 点在正上、顺时针 15° 一根；条区在半径
/// [rInner]..[rInner+len] 的环带内（EchoMusic 几何：spoke 高 100、bar 高 29）。
class _ClockDialPainter extends CustomPainter {
  _ClockDialPainter({
    required this.hourCounts24,
    required this.maxCount,
    required this.primary,
    required this.muted,
  });

  final List<int> hourCounts24;
  final int maxCount;
  final Color primary;
  final Color muted;

  static const double _barMax = 29;
  static const double _spoke = 100;
  static const double _barWidth = 6;
  static const double _barRadius = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    // 表盘 244 宽但辐条轨道只有 100——把辐条环带缩放到画布的实际内径，
    // 中心文字区（≈60px）留白。比例：track = (diameter-40)/2 对应 _spoke。
    final scale = (math.min(size.width, size.height) / 2 - 20) / _spoke;
    final rInner = (_spoke - _barMax) * scale;
    final barMax = _barMax * scale;
    final barWidth = _barWidth * scale;
    final mutedPaint = Paint()..color = muted.withValues(alpha: _kMutedBarAlpha);
    final activePaint = Paint()..color = primary;

    for (var hour = 0; hour < 24; hour++) {
      final count = hourCounts24[hour];
      final ratio = count > 0 ? count / maxCount : 0.0;
      final len = _barRatio(ratio) * barMax;
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(hour * 15 * math.pi / 180);
      // 本地系 0 点辐条在正上：条区 y ∈ [-(rInner+len), -rInner]。
      final rect = Rect.fromLTWH(
        -barWidth / 2,
        -(rInner + len),
        barWidth,
        len,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          rect,
          Radius.circular(_barRadius * scale),
        ),
        count > 0 ? activePaint : mutedPaint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ClockDialPainter old) =>
      old.hourCounts24 != hourCounts24 ||
      old.primary != primary ||
      old.muted != muted;
}

/// 黑胶场景：封面叠在唱片上（对齐 EchoMusic vinyl-scene 的视觉语义：
/// 唱片 112 + 4 道纹路 + 30px 主色芯；封面 116 左移叠放、倾 -8°）。
///
/// [cover] 为专辑封面 URL（空串时 [CoverBox] 走色种占位）。
class VinylScene extends StatelessWidget {
  const VinylScene({super.key, required this.cover, required this.primary});

  final String cover;

  /// 唱片中心芯的颜色（主题主色）。
  final Color primary;

  /// 深浅色唱片底（对齐 EchoMusic：深 `#202126` / 浅 `#30313A`）。
  static const Color _discDark = Color(0xFF202126);
  static const Color _discLight = Color(0xFF30313A);

  /// 纹路圈色（对齐 EchoMusic `#45464c`）。
  static const Color _ring = Color(0xFF45464C);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final disc = isDark ? _discDark : _discLight;
    const discSize = 112.0;
    const coverSize = 116.0;
    const height = 136.0;
    return SizedBox(
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // 唱片：相对封面右移 34px（对齐 EchoMusic 的叠放错位）。
          Transform.translate(
            offset: const Offset(34, -2),
            child: _VinylDisc(size: discSize, disc: disc, core: primary),
          ),
          // 封面：左移 16px、倾 -8°，盖在唱片上。
          Transform.translate(
            offset: const Offset(-16, 0),
            child: Transform.rotate(
              angle: -8 * math.pi / 180,
              child: CoverBox(
                seed: cover,
                size: coverSize,
                radius: const Radius.circular(3).x,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 唱片本体：底圆 + 4 道纹路圈 + 主色芯。
class _VinylDisc extends StatelessWidget {
  const _VinylDisc({required this.size, required this.disc, required this.core});

  final double size;
  final Color disc;
  final Color core;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: disc, shape: BoxShape.circle),
          ),
          // 纹路圈：98/82/66/50（对齐 EchoMusic vinyl-ring）。
          for (final ringSize in const [98.0, 82.0, 66.0, 50.0])
            Container(
              width: ringSize,
              height: ringSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.fromBorderSide(
                  BorderSide(color: VinylScene._ring),
                ),
              ),
            ),
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: core, shape: BoxShape.circle),
          ),
        ],
      ),
    );
  }
}
