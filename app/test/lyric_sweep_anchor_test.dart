import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/shared/widgets/lyrics_view.dart';

/// _ActiveLine 扫光重锚策略的纯逻辑测试：扫光单调不回拉、样本只纠偏、
/// 超阈值（350ms）判定 seek / 缓冲追赶。驱动方式是直接操作从
/// lyrics_view.dart 抽出的 [LyricSweepAnchor]（帧时钟用 Duration 模拟）。
void main() {
  /// 在 elapsed=1000ms、游标=10000ms 处锚定，帧时钟即 elapsed 的毫秒数。
  LyricSweepAnchor anchorAt({int posMs = 10000, int elapsedMs = 1000}) {
    return LyricSweepAnchor()
      ..hardReanchor(posMs, Duration(milliseconds: elapsedMs));
  }

  LyricSweepReanchorAction update(
    LyricSweepAnchor anchor, {
    required int sampleMs,
    required int elapsedMs,
    bool lineChanged = false,
    bool playingChanged = false,
    bool smooth = true,
  }) {
    return anchor.onUpdate(
      lineChanged: lineChanged,
      playingChanged: playingChanged,
      smooth: smooth,
      sampleMs: sampleMs,
      elapsed: Duration(milliseconds: elapsedMs),
    );
  }

  group('样本滞后于外推（阈值内）→ 不回拉、保持单调', () {
    test('delta<0 小幅度时 keepProjection 且外推值不变', () {
      final anchor = anchorAt();
      // elapsed=1500 时外推 = 10500；样本 10400（滞后 100ms）。
      final action = update(anchor, sampleMs: 10400, elapsedMs: 1500);
      expect(action, LyricSweepReanchorAction.keepProjection);
      expect(anchor.projectedAt(const Duration(milliseconds: 1500)), 10500);
      // 后续帧继续按外推前进，不曾回退到样本值。
      expect(anchor.projectedAt(const Duration(milliseconds: 1600)), 10600);
    });

    test('连续滞后样本下外推单调不减', () {
      final anchor = anchorAt();
      var prev = anchor.projectedAt(const Duration(milliseconds: 1000));
      for (var elapsedMs = 1100; elapsedMs <= 2000; elapsedMs += 100) {
        // 样本恒比外推慢 80ms（输出缓冲/节流滞后）。
        final sample = 10000 + (elapsedMs - 1000) - 80;
        update(anchor, sampleMs: sample, elapsedMs: elapsedMs);
        final cur = anchor.projectedAt(Duration(milliseconds: elapsedMs));
        expect(cur, greaterThanOrEqualTo(prev), reason: 'elapsed=$elapsedMs');
        prev = cur;
      }
      expect(prev, 11000);
    });

    test('delta==0 时也保持外推（无操作等价）', () {
      final anchor = anchorAt();
      final action = update(anchor, sampleMs: 10500, elapsedMs: 1500);
      expect(action, LyricSweepReanchorAction.keepProjection);
      expect(anchor.projectedAt(const Duration(milliseconds: 1500)), 10500);
    });
  });

  group('样本略领先 → 向前对齐', () {
    test('0<delta<阈值时 forwardAlign 到样本值', () {
      final anchor = anchorAt();
      // 外推 10500，样本 10550（领先 50ms）。
      final action = update(anchor, sampleMs: 10550, elapsedMs: 1500);
      expect(action, LyricSweepReanchorAction.forwardAlign);
      expect(anchor.projectedAt(const Duration(milliseconds: 1500)), 10550);
      expect(anchor.projectedAt(const Duration(milliseconds: 1600)), 10650);
    });
  });

  group('偏差超阈值（350ms）→ 硬重锚', () {
    test('向前大跳（缓冲追赶）硬重锚到样本值', () {
      final anchor = anchorAt();
      // 外推 10500，样本前进到 12000。
      final action = update(anchor, sampleMs: 12000, elapsedMs: 1500);
      expect(action, LyricSweepReanchorAction.hardReset);
      expect(anchor.projectedAt(const Duration(milliseconds: 1500)), 12000);
    });

    test('向后大跳（回退 seek）允许硬重锚回退', () {
      final anchor = anchorAt();
      final action = update(anchor, sampleMs: 9000, elapsedMs: 1500);
      expect(action, LyricSweepReanchorAction.hardReset);
      expect(anchor.projectedAt(const Duration(milliseconds: 1500)), 9000);
    });

    test('阈值边界：|delta|==350 不硬重锚，351 硬重锚', () {
      final lagAtBoundary = anchorAt();
      expect(
        update(lagAtBoundary, sampleMs: 10500 - 350, elapsedMs: 1500),
        LyricSweepReanchorAction.keepProjection,
      );

      final lagOver = anchorAt();
      expect(
        update(lagOver, sampleMs: 10500 - 351, elapsedMs: 1500),
        LyricSweepReanchorAction.hardReset,
      );
      expect(lagOver.projectedAt(const Duration(milliseconds: 1500)), 10149);

      final leadAtBoundary = anchorAt();
      expect(
        update(leadAtBoundary, sampleMs: 10500 + 350, elapsedMs: 1500),
        LyricSweepReanchorAction.forwardAlign,
      );

      final leadOver = anchorAt();
      expect(
        update(leadOver, sampleMs: 10500 + 351, elapsedMs: 1500),
        LyricSweepReanchorAction.hardReset,
      );
      expect(leadOver.projectedAt(const Duration(milliseconds: 1500)), 10851);
    });
  });

  group('切行 / 播放态翻转 → 硬重锚（与原暂停恢复语义一致）', () {
    test('切行即使样本小幅滞后也硬重锚', () {
      final anchor = anchorAt();
      final action = update(
        anchor,
        sampleMs: 10400,
        elapsedMs: 1500,
        lineChanged: true,
      );
      expect(action, LyricSweepReanchorAction.hardReset);
      expect(anchor.projectedAt(const Duration(milliseconds: 1500)), 10400);
    });

    test('播放态翻转即使样本小幅滞后也硬重锚', () {
      final anchor = anchorAt();
      final action = update(
        anchor,
        sampleMs: 10400,
        elapsedMs: 1500,
        playingChanged: true,
      );
      expect(action, LyricSweepReanchorAction.hardReset);
      expect(anchor.projectedAt(const Duration(milliseconds: 1500)), 10400);
    });

    test('播放态翻转在非平滑态（如刚暂停）仍硬重锚', () {
      final anchor = anchorAt();
      final action = update(
        anchor,
        sampleMs: 8000,
        elapsedMs: 1500,
        playingChanged: true,
        smooth: false,
      );
      expect(action, LyricSweepReanchorAction.hardReset);
      expect(anchor.projectedAt(const Duration(milliseconds: 1500)), 8000);
    });
  });

  group('非平滑态（暂停 / LRC）仅位置变化 → 不动锚', () {
    test('smooth=false 时位置样本不触发重锚', () {
      final anchor = anchorAt();
      final action = update(
        anchor,
        sampleMs: 20000,
        elapsedMs: 1500,
        smooth: false,
      );
      expect(action, LyricSweepReanchorAction.keepProjection);
      expect(anchor.projectedAt(const Duration(milliseconds: 1500)), 10500);
    });
  });
}
