import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 播放上下文：**心动模式必须带「当前歌单 id」**（协议硬约束）。
///
/// 为什么不放进 `PlayerState`：`player_controller.dart` 正被并行修改，
/// 而且歌单上下文属于「UI 播放入口知道、播放器不关心」的信息，放独立
/// provider 可以做到 `PlayerState` 零改动（见方案 §4 D2）。
///
/// 写入点：歌单详情 / 榜单详情 / 专辑详情的「播放全部」与单曲点播。
/// 不写入：搜索单曲、日推、云盘、FM（这些没有可用的 `playlistId`）。
class PlaybackContext {
  const PlaybackContext({this.playlistId = '', this.origin = ''});

  /// 服务端可识别的歌单 id；空串 = 无上下文。
  final String playlistId;

  /// 来源标记（仅用于日志/排查，如 `playlist` / `rank` / `album`）。
  final String origin;

  bool get hasPlaylist => playlistId.isNotEmpty;

  static const empty = PlaybackContext();

  PlaybackContext copyWith({String? playlistId, String? origin}) =>
      PlaybackContext(
        playlistId: playlistId ?? this.playlistId,
        origin: origin ?? this.origin,
      );

  @override
  bool operator ==(Object other) =>
      other is PlaybackContext &&
      other.playlistId == playlistId &&
      other.origin == origin;

  @override
  int get hashCode => Object.hash(playlistId, origin);

  @override
  String toString() => 'PlaybackContext($playlistId, origin=$origin)';
}

class PlaybackContextController extends Notifier<PlaybackContext> {
  @override
  PlaybackContext build() => PlaybackContext.empty;

  /// 有歌单语义的入口播放时写入。
  void setPlaylist(String playlistId, {String origin = ''}) {
    final id = playlistId.trim();
    if (id.isEmpty) {
      clear();
      return;
    }
    state = PlaybackContext(playlistId: id, origin: origin);
  }

  /// 进入无歌单语义的播放（搜索/日推/云盘）时清空，避免心动模式误用旧上下文。
  void clear() {
    if (!state.hasPlaylist && state.origin.isEmpty) return;
    state = PlaybackContext.empty;
  }
}

final playbackContextProvider =
    NotifierProvider<PlaybackContextController, PlaybackContext>(
      PlaybackContextController.new,
    );