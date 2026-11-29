import 'dart:async';

import '../source/music_platform.dart';

/// 一次「本地还有登录态、服务端却判定会话失效」的上报。
///
/// 与「本来就没登录」区分：这种情况必须让用户做一次选择（重登 / 清空），
/// 否则会一直停在「看起来已登录、云端功能全挂」的状态。
class SessionExpiredNotice {
  const SessionExpiredNotice({required this.platform, required this.message});

  final MusicPlatform platform;
  final String message;

  @override
  String toString() => 'SessionExpiredNotice(${platform.name}: $message)';
}

/// 全局会话过期事件。
///
/// 用独立单例而不是 Riverpod：识别发生在没有 `ref` 的数据层
/// （`KugouSource` / `NeteaseClient`），与 `AuthTokenHolder` 同一定位。
/// 根组件 `SessionExpiryGate` 订阅后弹窗。
class SessionExpiryBus {
  final _controller = StreamController<SessionExpiredNotice>.broadcast();

  /// 尚未被消费的源。同一源在处理完之前重复失败只算一次，避免「我的」页
  /// 并发拉歌单 + 我喜欢时弹两个一样的窗。
  final _pending = <MusicPlatform, String>{};

  Stream<SessionExpiredNotice> get stream => _controller.stream;

  /// 还没被弹窗消费的通知；根组件挂载时补发，防止首帧前的事件丢掉。
  Map<MusicPlatform, String> get pending => Map.unmodifiable(_pending);

  /// 上报一次过期。返回 `true` 表示是新事件（已推给监听者）。
  bool report(MusicPlatform platform, String message) {
    if (_pending.containsKey(platform)) return false;
    _pending[platform] = message;
    _controller.add(SessionExpiredNotice(platform: platform, message: message));
    return true;
  }

  /// 用户已处理（选完按钮）或该源已由别处退出登录。
  void resolve(MusicPlatform platform) => _pending.remove(platform);

  /// 仅测试用：清空内部状态（不关闭 stream）。
  void resetForTest() => _pending.clear();
}

final sessionExpiryBus = SessionExpiryBus();