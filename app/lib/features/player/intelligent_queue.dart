import 'dart:async';

import '../../core/models/track.dart';

/// 心动模式续流状态。
enum IntelligentQueueStatus {
  /// 可续流。
  idle,

  /// 冷却中（刚失败/刚空手），期内不请求。
  coolingDown,

  /// 连续空响应达到上限：本轮不再续流，等用户重新开启。
  exhausted,

  /// 能力被禁用（如登录失效）：本轮不再续流。
  disabled,
}

/// 心动模式续流引擎（**纯逻辑，不依赖 Flutter / 播放器**）。
///
/// 职责边界（见 `docs/心动模式实现方案.md` §4 D3）：
/// - 只决定「该不该拉、拉多少、拉回来的哪些要」；
/// - 不碰播放队列、不碰 UI、不改 `PlayerState`；
/// - 由播放侧在「未播曲目不足」时调用 [shouldRefill] + [refill]。
///
/// 失败语义：
/// - 拉取抛错 → 冷却 [cooldown]，**不向上抛**（续流是旁路，不能打断播放）；
/// - 空结果 → 连续计数，达 [maxConsecutiveEmpty] 转 [IntelligentQueueStatus.exhausted]；
/// - 全是重复曲 → 提升批量（3→5）再试，仍重复则按空处理。
class IntelligentQueueEngine {
  IntelligentQueueEngine({
    required this.fetch,
    this.initialCount = 3,
    this.escalatedCount = 5,
    this.cooldown = const Duration(seconds: 60),
    this.maxConsecutiveEmpty = 3,
    this.maxAppend = 30,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Future<List<Track>> Function({
    required Track seed,
    required String playlistId,
    int count,
  })
  fetch;
  final DateTime Function() _clock;

  final int initialCount;
  final int escalatedCount;
  final Duration cooldown;
  final int maxConsecutiveEmpty;

  /// 单次最多追加入队的曲目数。
  ///
  /// **实测（2026-11-29）**：`count` 参数服务端不认——传 `count: 3` 实际回
  /// 146 条。不能把整批塞进队列，故引擎侧封顶。
  final int maxAppend;

  /// 当前批量（连续重复后会上调）。
  int _count = 0;
  int _consecutiveEmpty = 0;
  int _consecutiveDuplicate = 0;
  DateTime? _cooldownUntil;
  bool _exhausted = false;
  bool _disabled = false;

  int get currentCount => _count == 0 ? initialCount : _count;
  int get consecutiveEmpty => _consecutiveEmpty;

  IntelligentQueueStatus get status {
    if (_disabled) return IntelligentQueueStatus.disabled;
    if (_exhausted) return IntelligentQueueStatus.exhausted;
    final until = _cooldownUntil;
    if (until != null && _clock().isBefore(until)) {
      return IntelligentQueueStatus.coolingDown;
    }
    return IntelligentQueueStatus.idle;
  }

  /// 是否该续流：未播不足 [threshold] 首、且引擎可用。
  bool shouldRefill({required int remaining, int threshold = 1}) =>
      remaining <= threshold && status == IntelligentQueueStatus.idle;

  /// 重新开启（用户手动打开心动模式 / 重新登录）时重置所有内部状态。
  void reset() {
    _count = 0;
    _consecutiveEmpty = 0;
    _consecutiveDuplicate = 0;
    _cooldownUntil = null;
    _exhausted = false;
    _disabled = false;
  }

  /// 标记禁用（如登录失效），本轮不再续流。
  void disable() {
    _disabled = true;
  }

  /// 拉取下一批并过滤：去重（对 [queue] 与批内）、剔除无效曲。
  ///
  /// 返回「可以追加入队」的曲目；空列表表示这次没有新东西（调用方无需处理）。
  Future<List<Track>> refill({
    required Track seed,
    required String playlistId,
    required List<Track> queue,
  }) async {
    if (status != IntelligentQueueStatus.idle) return const [];
    final count = currentCount;
    List<Track> fetched;
    try {
      fetched = await fetch(
        seed: seed,
        playlistId: playlistId,
        count: count,
      );
    } catch (_) {
      _coolDown();
      return const [];
    }

    if (fetched.isEmpty) {
      _consecutiveEmpty += 1;
      _consecutiveDuplicate = 0;
      if (_consecutiveEmpty >= maxConsecutiveEmpty) {
        _exhausted = true;
      } else {
        _coolDown();
      }
      return const [];
    }

    final seen = <String>{
      for (final t in queue) t.identityKey,
    };
    final fresh = <Track>[];
    for (final t in fetched) {
      if (t.id.isEmpty) continue;
      if (!seen.add(t.identityKey)) continue;
      fresh.add(t);
    }

    if (fresh.isEmpty) {
      // 全重复：先加大批量再试一次，别急着判死。
      _consecutiveDuplicate += 1;
      if (_consecutiveDuplicate >= 2) {
        _consecutiveEmpty += 1;
        _consecutiveDuplicate = 0;
        if (_consecutiveEmpty >= maxConsecutiveEmpty) {
          _exhausted = true;
        }
      } else {
        _count = escalatedCount;
      }
      _coolDown();
      return const [];
    }

    // 有货：计数归零，批量回到初始值（下一轮重新观察是否重复）。
    _consecutiveEmpty = 0;
    _consecutiveDuplicate = 0;
    _count = 0;
    _cooldownUntil = null;
    // `count` 不生效（实测回 146 条）：引擎侧封顶，避免队列被一次性塞爆。
    return fresh.length > maxAppend ? fresh.sublist(0, maxAppend) : fresh;
  }

  void _coolDown() {
    _cooldownUntil = _clock().add(cooldown);
  }
}