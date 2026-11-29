import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/track.dart';
import '../../core/source/capabilities.dart';
import '../../core/source/music_platform.dart';
import '../../core/source/registry.dart';
import '../../core/theme/overtone_theme.dart';
import 'intelligent_queue.dart';
import 'playback_context.dart';
import 'player_controller.dart';
import 'package:overtone/l10n/l10n.dart';

/// 心动模式入口可用性（方案 §4 D5 的三重判定）。
enum IntelligentModeGate {
  /// 能力 + 登录态 + 歌单上下文齐备。
  available,

  /// 该源没有心动模式能力（酷狗）。
  unsupported,

  /// 有上下文但未登录。
  needsLogin,

  /// 已登录但当前播放没有歌单上下文。
  noContext,
}

/// 心动模式开关（state = 是否开启）。
///
/// 只持有「开关 + 续流引擎」；**不碰 `PlayerState`**，追加队列走既有的
/// `PlayerController.appendToQueue`（方案 §4 D4：不加枚举值）。
class IntelligentModeController extends Notifier<bool> {
  IntelligentQueueEngine? _engine;

  @override
  bool build() => false;

  IntelligentModeGate gateFor({
    required MusicPlatform platform,
    required PlaybackContext context,
  }) {
    final source = musicSourceRegistry?.capability<IntelligentPlaySource>(
      platform,
    );
    if (source == null) return IntelligentModeGate.unsupported;
    if (!context.hasPlaylist) return IntelligentModeGate.noContext;
    if (!source.isLoggedIn) return IntelligentModeGate.needsLogin;
    return IntelligentModeGate.available;
  }

  /// 开启：建引擎（重置冷却/计数）。调用方须先过 [gateFor]。
  void enable({required MusicPlatform platform}) {
    final source = musicSourceRegistry?.capability<IntelligentPlaySource>(
      platform,
    );
    if (source == null) return;
    _engine = IntelligentQueueEngine(
      fetch: ({required Track seed, required String playlistId, count = 3}) =>
          source.nextIntelligentTracks(
            seed: seed,
            playlistId: playlistId,
            count: count,
          ),
    );
    state = true;
  }

  void disable() {
    _engine = null;
    state = false;
  }

  /// 播放侧喂数据：未播不足时补歌并追加到队列尾部。
  ///
  /// 失败/空手由 [IntelligentQueueEngine] 内部冷却，不会抛到 UI。
  Future<void> maybeRefill({
    required Track seed,
    required String playlistId,
    required List<Track> queue,
    required int remaining,
  }) async {
    final engine = _engine;
    if (!state || engine == null) return;
    if (!engine.shouldRefill(remaining: remaining)) return;
    final fresh = await engine.refill(
      seed: seed,
      playlistId: playlistId,
      queue: queue,
    );
    if (fresh.isEmpty) return;
    await ref.read(playerControllerProvider.notifier).appendToQueue(fresh);
  }
}

final intelligentModeProvider =
    NotifierProvider<IntelligentModeController, bool>(
      IntelligentModeController.new,
    );

/// 播放页的「心动模式」按钮。
///
/// 只认能力与状态：不可用（无能力/未登录/无歌单上下文）时**整块不渲染**
/// （与本仓「能力显隐」约定一致，不做灰态假入口）。
///
/// 续流触发也放在这里：`ref.listen` 播放状态，曲目变化时若未播不足就补歌。
/// 这样无需改动 `player_controller` / `full_player_page` 的既有逻辑。
class IntelligentModeButton extends ConsumerWidget {
  const IntelligentModeButton({super.key, required this.track});

  final Track track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = OvertoneTheme.of(context);
    final contextPlaylist = ref.watch(playbackContextProvider);
    final on = ref.watch(intelligentModeProvider);
    final gate = ref
        .read(intelligentModeProvider.notifier)
        .gateFor(platform: track.platform, context: contextPlaylist);

    // 曲目/队列变化时补歌（播放器是唯一真相源，不另存状态）。
    ref.listen(playerControllerProvider, (prev, next) {
      if (!ref.read(intelligentModeProvider)) return;
      if (prev?.currentIndex == next.currentIndex &&
          prev?.queue.length == next.queue.length) {
        return;
      }
      final current = next.current;
      if (current == null) return;
      final ctx = ref.read(playbackContextProvider);
      if (!ctx.hasPlaylist) return;
      ref
          .read(intelligentModeProvider.notifier)
          .maybeRefill(
            seed: current,
            playlistId: ctx.playlistId,
            queue: next.queue,
            remaining: next.queue.length - next.currentIndex - 1,
          );
    });

    if (gate != IntelligentModeGate.available && !on) {
      return const SizedBox.shrink();
    }

    return IconButton(
      onPressed: () {
        final notifier = ref.read(intelligentModeProvider.notifier);
        if (on) {
          notifier.disable();
          return;
        }
        if (gate != IntelligentModeGate.available) return;
        notifier.enable(platform: track.platform);
      },
      tooltip: on
          ? context.l10n.xinDongMoShiYiKaiQi
          : context.l10n.xinDongMoShi,
      icon: Icon(
        Icons.auto_awesome_rounded,
        size: 20,
        color: on ? theme.primary : null,
      ),
    );
  }
}