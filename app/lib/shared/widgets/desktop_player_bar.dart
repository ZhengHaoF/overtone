import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/playback_source.dart';
import '../../core/platform.dart';
import '../../core/theme/archive_skin.dart';
import '../../core/theme/hero_tags.dart';
import '../../core/theme/overtone_theme.dart';
import '../../core/theme/overtone_tokens.dart';
import '../../features/desktop_lyric/desktop_lyric_bridge.dart';
import '../../features/fm/fm_controller.dart';
import '../../features/likes/likes_controller.dart';
import '../../features/mv/mv_entry.dart';
import '../../features/player/player_controller.dart';
import '../../features/settings/settings_controller.dart';
import 'archive_chrome.dart';
import 'archive_controls.dart';
import 'common.dart';
import 'cover_box.dart';
import 'magi_chrome.dart';
import 'player_icon_buttons.dart';
import 'quality_sheet.dart';
import 'queue_sheet.dart';
import 'archive_skin_scope.dart';
import 'package:overtone/l10n/l10n.dart';

/// Desktop bottom playback bar: persistent, full-featured player controls
/// suited for wide screens (Spotify / NetEase Cloud Music desktop style).
class DesktopPlayerBar extends ConsumerStatefulWidget {
  const DesktopPlayerBar({super.key});

  @override
  ConsumerState<DesktopPlayerBar> createState() => _DesktopPlayerBarState();
}

class _DesktopPlayerBarState extends ConsumerState<DesktopPlayerBar> {
  bool _isDraggingProgress = false;
  double _dragProgress = 0.0;
  double _lastVolume = 0.8;

  /// Local volume value while the slider is being dragged. Writing each
  /// `onChanged` straight to the controller rebuilt the whole player bar.
  double? _volumeDraft;

  /// 封面「展开播放器」提示的 hover 态：罩层 + 图标一起淡入淡出。
  ///
  /// 静息时封面保持全彩，不再常驻压暗 —— 与 `TrackTile` 行级 hover 显隐
  /// （`common.dart`）同一套口径。本组件只挂桌面分支（`root_shell.dart`），
  /// 触屏走 MiniPlayerBar，不存在「无 hover 设备看不到入口」的问题。
  bool _coverHovered = false;

  // Stable tear-offs so MouseRegion doesn't see new closures every rebuild.
  void _handleCoverEnter(PointerEnterEvent _) {
    if (_coverHovered) return;
    setState(() => _coverHovered = true);
  }

  void _handleCoverExit(PointerExitEvent _) {
    if (!_coverHovered || !mounted) return;
    setState(() => _coverHovered = false);
  }

  static String _formatDuration(int ms) {
    if (ms <= 0) return '00:00';
    final safe = ms < 0 ? 0 : ms;
    final d = Duration(milliseconds: safe);
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = OvertoneTheme.of(context);
    final archive = ArchiveSkinActive.of(context);
    final magi = ArchiveSkinActive.skinOf(context).isEva;
    final glass = ArchiveSkinActive.skinOf(context).isGlass;
    final light = theme.palette.isLight;
    final ev = context.eva;
    final player = ref.watch(playerControllerProvider);
    final controller = ref.read(playerControllerProvider.notifier);
    final track = player.current;

    final duration = player.durationMs <= 0 ? 1 : player.durationMs;

    final isLiked =
        track != null && ref.watch(likesProvider).any((t) => t.id == track.id);

    final content = Row(
      children: [
        // ---------------- 左侧：歌曲信息 ----------------
        SizedBox(
          // 与右侧等宽（300）：左右等宽 → 中间 `Expanded` 对称 →
          // 控制键+进度条才是真正的「窗口居中」，而不是「剩余空间居中」。
          //
          // ⚠️ 历史坑：这里曾包过 `Flexible`（fit: loose），它会和中间的
          // `Expanded` 平分剩余宽度，而自身只用 ≤340，多分到的部分退不回去，
          // 导致右侧白白空出约 794px（2576 宽窗口实测）。现为固定宽 + 非 flex。
          width: 300,
            child: track == null
                ? Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: theme.surfaceElevated,
                          borderRadius: BorderRadius.circular(
                            OvertoneRadius.tag,
                          ),
                        ),
                        child: Icon(
                          Icons.music_note_rounded,
                          color: theme.textTertiary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          context.l10n.zanWuBoFangYinYue,
                          style: theme.caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      // 封面（点击进播放器；展开提示仅 hover 浮现）
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        onEnter: _handleCoverEnter,
                        onExit: _handleCoverExit,
                        child: Semantics(
                          button: true,
                          label: context.l10n.chaKanXiangQing,
                          child: GestureDetector(
                            onTap: () => context.push('/player'),
                            child: Container(
                              decoration: archive
                                  ? BoxDecoration(
                                      border: Border.all(
                                        color: ArchiveChrome.lineStrong(theme),
                                      ),
                                    )
                                  : null,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  CoverHero(
                                    tag: OvertoneHeroTags.playerCover(track.id),
                                    seed: track.coverUrl,
                                    size: 50,
                                    radius: archive ? 0 : 8,
                                  ),
                                  // 罩层 + 图标整体淡入：静息态封面全彩，
                                  // 不再常驻压暗（对齐 TrackTile 行级 hover）。
                                  AnimatedOpacity(
                                    opacity: _coverHovered ? 1 : 0,
                                    duration: const Duration(milliseconds: 140),
                                    child: Container(
                                      width: 50,
                                      height: 50,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(
                                          archive ? 0 : OvertoneRadius.tag,
                                        ),
                                        color: Colors.black.withValues(
                                          alpha: 0.25,
                                        ),
                                      ),
                                      child: Icon(
                                        Icons.open_in_full_rounded,
                                        size: 16,
                                        color: theme.onCoverMuted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      // 歌名与歌手
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // 第一行：标题 · 歌手
                            Row(
                              children: [
                                Flexible(
                                  child: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: Semantics(
                                button: true,
                                child: GestureDetector(
                                  onTap: () => context.push('/player'),
                                  child: Text(
                                    track.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.body.copyWith(
                                      fontWeight: archive || magi
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                      fontSize: 15,
                                      height: 1.2,
                                      letterSpacing: archive ? -0.2 : null,
                                      color: magi ? ev.textPrimary : null,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '·',
                                  style: theme.caption.copyWith(
                                    color: theme.textTertiary,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: MouseRegion(
                              cursor: track.hasArtistId
                                  ? SystemMouseCursors.click
                                  : SystemMouseCursors.basic,
                              child: Semantics(
                                button: track.hasArtistId,
                                enabled: track.hasArtistId,
                                child: GestureDetector(
                                  onTap: artistTapFor(context, track),
                                  // MAGI：np-artist 朱红反色小条；其余皮肤纯文本。
                                  child: magi
                                      ? Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1.5,
                                          ),
                                          color: ev.accent,
                                          child: Text(
                                            track.artist,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              height: 1.2,
                                              color: ev.textOnAccent,
                                            ),
                                          ),
                                        )
                                      : Text(
                                          track.artist,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.caption.copyWith(
                                            fontSize: 12,
                                            height: 1.2,
                                            letterSpacing: archive ? 0.4 : null,
                                          ),
                                        ),
                                ),
                              ),
                            ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            // 第二行：收藏 / MV（参考图把动作图标下移，横向更省空间）
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                LikeButton(
                                  liked: isLiked,
                                  onToggle: () => ref
                                      .read(likesProvider.notifier)
                                      .toggle(track),
                                  size: 18,
                                  activeColor: theme.favorite,
                                  inactiveColor: theme.textTertiary,
                                ),
                                const SizedBox(width: 6),
                                MvEntryButton(track: track, size: 18),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
        ),

        // ---------------- 中间：控制按钮 + 进度条 ----------------
        Expanded(
          child: LayoutBuilder(
            builder: (context, barCons) {
              // 参考图：进度条约占窗口宽的 36%（它 1920 宽下约 700px）。
              // 必须给**确定宽度**：只给 maxWidth 时 Column 在 loose 约束下会按
              // 子项固有宽收缩，进度条被压成 200px。窄窗用下限 460 自动收缩。
              const preferred = 0.40;
              final groupWidth = (barCons.maxWidth * preferred)
                  .clamp(460.0, 1000.0)
                  .toDouble()
                  .clamp(0.0, barCons.maxWidth);
              return Center(
                child: SizedBox(
                  width: groupWidth,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                // 控制按钮栏
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // 循环模式
                      _buildLoopModeButton(player, controller, theme),
                      const SizedBox(width: 8),

                      // 上一首
                      IconButton(
                        tooltip: context.l10n.shangYiShou,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        onPressed: player.canStepBack
                            ? () => controller.previous()
                            : null,
                        icon: const Icon(Icons.skip_previous_rounded, size: 24),
                        color: player.canStepBack
                            ? theme.textPrimary
                            : theme.textTertiary,
                      ),
                      const SizedBox(width: 8),

                      // 播放 / 暂停
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: archive || magi
                              ? BoxShape.rectangle
                              : BoxShape.circle,
                          color: magi
                              ? ev.textPrimary
                              : (archive ? theme.textPrimary : theme.primary),
                          borderRadius: archive || magi
                              ? BorderRadius.circular(archive ? 2 : 0)
                              : null,
                        ),
                        child: IconButton(
                          tooltip: player.isPlaying
                              ? context.l10n.zanTing
                              : context.l10n.boFang,
                          padding: EdgeInsets.zero,
                          onPressed: () => controller.togglePlay(),
                          icon: PlayPauseIcon(
                            playing: player.isPlaying,
                            size: 24,
                            color: archive
                                ? theme.surface
                                : (magi ? ev.bgBase : Colors.white),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),

                      // 下一首
                      IconButton(
                        tooltip: context.l10n.xiaYiShou,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        onPressed: () => controller.next(),
                        icon: const Icon(Icons.skip_next_rounded, size: 24),
                        color: theme.textPrimary,
                      ),
                      const SizedBox(width: 8),

                      // FM 不喜欢按钮（仅在 FM 播放时显示）
                      if (player.queueSource == PlaybackQueueSource.fm) ...[
                        IconButton(
                          tooltip: context.l10n.buXiHuanBingTiaoGuo,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onPressed: () =>
                              ref.read(fmControllerProvider.notifier).dislike(),
                          icon: const Icon(Icons.thumb_down_rounded, size: 20),
                          color: theme.textSecondary,
                        ),
                      ],
                    ],
                  ),
                ),

                // 进度条 — only this row tracks the live cursor.
                SizedBox(
                  height: 18,
                  child: PlayerPositionBuilder(
                    builder: (context, positionMs) {
                      final currentPos = _isDraggingProgress
                          ? (_dragProgress * duration).round()
                          : positionMs.clamp(0, duration);
                      final progress = (currentPos / duration).clamp(0.0, 1.0);
                      return Row(
                        children: [
                          // 时间标签用固定宽 + FittedBox：`Flexible` 是 loose flex，
                          // 会和 `Expanded` 滑条平分宽度且用不完余量退不回去，
                          // 滑条就会被挤成 ~150px、整组看着很偏。
                          SizedBox(
                            width: 44,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                _formatDuration(currentPos),
                                style: archive || magi
                                    ? theme.caption.copyWith(
                                        letterSpacing: 0.6,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                        color: magi ? ev.textSecondary : null,
                                      )
                                    : theme.caption.copyWith(
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: magi
                                ? MagiProgressRule(
                                    value: progress,
                                    onDrag: (v) {
                                      setState(() {
                                        _isDraggingProgress = true;
                                        _dragProgress = v;
                                      });
                                    },
                                    onEnd: (v) {
                                      controller.seekTo((v * duration).round());
                                      setState(() {
                                        _isDraggingProgress = false;
                                      });
                                    },
                                  )
                                : archive
                                ? ArchiveProgressRule(
                                    value: progress,
                                    onDrag: (v) {
                                      setState(() {
                                        _isDraggingProgress = true;
                                        _dragProgress = v;
                                      });
                                    },
                                    onEnd: (v) {
                                      controller.seekTo((v * duration).round());
                                      setState(() {
                                        _isDraggingProgress = false;
                                      });
                                    },
                                  )
                                : SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      trackHeight: 3,
                                      thumbShape: const RoundSliderThumbShape(
                                        enabledThumbRadius: 5,
                                      ),
                                      overlayShape:
                                          const RoundSliderOverlayShape(
                                            overlayRadius: 10,
                                          ),
                                      activeTrackColor: theme.primary,
                                      inactiveTrackColor: theme.divider,
                                      thumbColor: theme.primary,
                                    ),
                                    child: Slider(
                                      value: progress,
                                      onChanged: (v) {
                                        setState(() {
                                          _isDraggingProgress = true;
                                          _dragProgress = v;
                                        });
                                      },
                                      onChangeEnd: (v) {
                                        controller.seekTo(
                                          (v * duration).round(),
                                        );
                                        setState(() {
                                          _isDraggingProgress = false;
                                        });
                                      },
                                    ),
                                  ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 48,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                '-${_formatDuration((duration - currentPos).clamp(0, duration))}',
                                style: archive || magi
                                    ? theme.caption.copyWith(
                                        letterSpacing: 0.6,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                        color: magi ? ev.accent : null,
                                      )
                                    : theme.caption.copyWith(
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                  ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),

        // ---------------- 右侧：音质、音量、桌面歌词、播放列表 ----------------
        SizedBox(
          width: 300,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                // 音质标识（点击可调音质）
                if (track != null)
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Semantics(
                      button: true,
                      label: context.l10n.yinZhiXuanZe,
                      child: GestureDetector(
                        onTap: () => showQualitySheet(context, ref),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: QualityBadge(
                            label:
                                player.resolvedQuality?.label ??
                                context.l10n.biaoZhun,
                            solid:
                                player.resolvedQuality == AppQuality.sq ||
                                player.resolvedQuality == AppQuality.hiRes,
                          ),
                        ),
                      ),
                    ),
                  ),

                const SizedBox(width: 8),

                // 音量控制（含鼠标滚轮监听）
                Listener(
                  onPointerSignal: (pointerSignal) {
                    if (pointerSignal is PointerScrollEvent) {
                      final delta = pointerSignal.scrollDelta.dy;
                      final newVol = (player.volume - delta * 0.0008).clamp(
                        0.0,
                        1.0,
                      );
                      controller.setVolume(newVol);
                    }
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: player.volume == 0
                            ? context.l10n.huiFuYinLiang
                            : context.l10n.jingYin,
                        icon: Icon(
                          player.volume == 0
                              ? Icons.volume_off_rounded
                              : player.volume < 0.5
                              ? Icons.volume_down_rounded
                              : Icons.volume_up_rounded,
                          size: 20,
                          color: theme.textSecondary,
                        ),
                        onPressed: () {
                          if (player.volume > 0) {
                            _lastVolume = player.volume;
                            controller.setVolume(0);
                          } else {
                            controller.setVolume(
                              _lastVolume > 0 ? _lastVolume : 0.7,
                            );
                          }
                        },
                      ),
                      SizedBox(
                        width: 76,
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: archive ? 2 : 3,
                            thumbShape: RoundSliderThumbShape(
                              enabledThumbRadius: archive ? 3 : 4,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 8,
                            ),
                            activeTrackColor: theme.textSecondary,
                            inactiveTrackColor: theme.divider,
                            thumbColor: theme.textPrimary,
                          ),
                          child: Slider(
                            value:
                                _volumeDraft ?? player.volume.clamp(0.0, 1.0),
                            // Only commit on release: `onChanged` fires on every
                            // mouse move, and `setVolume` writes global state,
                            // which rebuilt the whole bar mid-drag.
                            onChanged: (v) => setState(() => _volumeDraft = v),
                            onChangeEnd: (v) {
                              setState(() => _volumeDraft = null);
                              controller.setVolume(v);
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 4),

                // 桌面歌词开关（与设置页 / 托盘 / 标题栏同一状态）
                if (isDesktopPlatform) _DesktopLyricToggle(theme: theme),

                const SizedBox(width: 4),

                // 播放列表
                IconButton(
                  tooltip: context.l10n.boFangDuiLie,
                  onPressed: () => showQueueSheet(context, ref),
                  icon: Icon(
                    Icons.queue_music_rounded,
                    size: 24,
                    color: theme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    return Container(
      height: 76,
      decoration: BoxDecoration(
        // 玻璃皮肤：播放栏只有染色 + 顶部 rim（背后是窗口底色，无内容可采样）。
        color: magi
            ? ev.bgBase
            : glass
            ? null
            : theme.surface,
        gradient: glass
            ? LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: light
                    ? [
                        Colors.white.withValues(alpha: 0.72),
                        theme.surface.withValues(alpha: 0.52),
                      ]
                    : [
                        theme.surfaceElevated.withValues(alpha: 0.62),
                        theme.surface.withValues(alpha: 0.50),
                      ],
              )
            : null,
        border: Border(
          top: BorderSide(
            color: magi
                ? ev.textPrimary
                : glass
                ? Colors.white.withValues(alpha: light ? 0.80 : 0.14)
                : (archive ? ArchiveChrome.lineStrong(theme) : theme.divider),
            width: magi ? 2 : 1,
          ),
        ),
        boxShadow: magi
            ? null
            : archive
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: glass ? 0.10 : 0.18),
                  offset: const Offset(0, -3),
                  blurRadius: 10,
                ),
              ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: content,
    );
  }

  Widget _buildLoopModeButton(
    PlayerState player,
    PlayerController controller,
    OvertoneTheme theme,
  ) {
    final (icon, tip) = switch (player.mode) {
      PlayerLoopMode.listLoop => (
        Icons.repeat_rounded,
        context.l10n.lieBiaoXunHuan,
      ),
      PlayerLoopMode.single => (
        Icons.repeat_one_rounded,
        context.l10n.danQuXunHuan,
      ),
      PlayerLoopMode.shuffle => (
        Icons.shuffle_rounded,
        context.l10n.suiJiBoFang,
      ),
      PlayerLoopMode.order => (
        Icons.arrow_right_alt_rounded,
        context.l10n.shunXuBoFang,
      ),
    };
    return IconButton(
      tooltip: tip,
      onPressed: () => controller.cycleMode(),
      icon: Icon(icon, size: 20, color: theme.textSecondary),
    );
  }
}

/// 底栏「桌面歌词」开关：图标高亮表示已开启，与托盘/设置/标题栏同状态。
class _DesktopLyricToggle extends ConsumerWidget {
  const _DesktopLyricToggle({required this.theme});

  final OvertoneTheme theme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(
      settingsControllerProvider.select((s) => s.desktopLyricEnabled),
    );
    return IconButton(
      tooltip: enabled
          ? context.l10n.guanBiZhuoMianGeCi
          : context.l10n.kaiQiZhuoMianGeCi,
      onPressed: () => DesktopLyricBridge.instance?.toggle(),
      icon: Icon(
        Icons.lyrics_rounded,
        size: 24,
        color: enabled ? theme.primary : theme.textSecondary,
      ),
    );
  }
}
