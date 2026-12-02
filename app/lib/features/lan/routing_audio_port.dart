import 'dart:async';

import 'lan_player_port.dart';
import '../player/audio_player_port.dart';

/// 引擎路由：车机会话激活时把「下一次加载」切到 [LanPlayerPort]（车机渲染），
/// 否则走平台引擎。已在播的曲目不迁移，切歌自然生效。
///
/// PlayerController 对此无感知——它只认 [AudioPlayerPort] 接口。
class RoutingAudioPort implements AudioPlayerPort {
  RoutingAudioPort(this._base) {
    _owner = _base;
    _subscribe(_base);
  }

  final AudioPlayerPort _base;
  LanPlayerPort? _lan;
  late AudioPlayerPort _owner;
  bool _lanActive = false;
  bool _disposed = false;

  final _positionCtl = StreamController<Duration>.broadcast();
  final _bufferedCtl = StreamController<Duration>.broadcast();
  final _durationCtl = StreamController<Duration?>.broadcast();
  final _playingCtl = StreamController<bool>.broadcast();
  final _completionCtl = StreamController<PlayerIdleReason>.broadcast();

  final _subs = <StreamSubscription<dynamic>>[];

  AudioPlayerPort get owner => _owner;

  void _subscribe(AudioPlayerPort port) {
    _subs.add(port.positionStream.listen((d) {
      if (identical(port, _owner) && !_disposed) _positionCtl.add(d);
    }));
    _subs.add(port.bufferedPositionStream.listen((d) {
      if (identical(port, _owner) && !_disposed) _bufferedCtl.add(d);
    }));
    _subs.add(port.durationStream.listen((d) {
      if (identical(port, _owner) && !_disposed) _durationCtl.add(d);
    }));
    _subs.add(port.playingStream.listen((b) {
      if (identical(port, _owner) && !_disposed) _playingCtl.add(b);
    }));
    _subs.add(port.completionStream.listen((r) {
      if (identical(port, _owner) && !_disposed) _completionCtl.add(r);
    }));
  }

  /// 车机会话激活/断开时由 LanSessionController 调。
  void setLan(LanPlayerPort? port) {
    if (_disposed) return;
    if (identical(_lan, port)) return;
    _lanActive = port != null;
    _lan = port;
    if (port != null) _subscribe(port);
    // 下一次 playUrl 决定 owner；当前 owner 不动
  }

  AudioPlayerPort _route() {
    if (_lanActive && _lan != null) return _lan!;
    return _base;
  }

  @override
  Future<void> playUrl(
    String url, {
    Map<String, String>? headers,
    bool play = true,
    double speed = 1.0,
  }) async {
    final next = _route();
    final prev = _owner;
    _owner = next;
    if (!identical(prev, next)) {
      // 换渲染端时旧引擎必须停：只是把 owner 换成 LAN 的话，本地播放器会继续
      // 出声（车机这边也加载了同一首），听起来像「两边都在放、车机却显示暂停」。
      try {
        await prev.stop();
      } catch (_) {}
    }
    await _owner.playUrl(url, headers: headers, play: play, speed: speed);
  }

  @override
  Future<void> play() => _owner.play();

  @override
  Future<void> pause() => _owner.pause();

  @override
  Future<void> stop() => _owner.stop();

  @override
  Future<void> seek(Duration position) => _owner.seek(position);

  @override
  Future<void> setSpeed(double speed) => _owner.setSpeed(speed);

  @override
  Future<void> setVolume(double volume) => _owner.setVolume(volume);

  @override
  Stream<Duration> get positionStream => _positionCtl.stream;

  @override
  Stream<Duration> get bufferedPositionStream => _bufferedCtl.stream;

  @override
  Stream<Duration?> get durationStream => _durationCtl.stream;

  @override
  Stream<bool> get playingStream => _playingCtl.stream;

  @override
  Stream<PlayerIdleReason> get completionStream => _completionCtl.stream;

  @override
  Future<void> dispose() async {
    _disposed = true;
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    await _positionCtl.close();
    await _bufferedCtl.close();
    await _durationCtl.close();
    await _playingCtl.close();
    await _completionCtl.close();
    await _lan?.dispose();
    await _base.dispose();
  }
}

RoutingAudioPort? _globalRouting;

/// PlayerController.build 创建路由端口时注册，供 LanSessionController 取用。
void registerGlobalRouting(RoutingAudioPort port) => _globalRouting = port;

RoutingAudioPort? get globalRouting => _globalRouting;
