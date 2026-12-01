import 'dart:async';

import 'package:flutter/foundation.dart';

import '../player/audio_player_port.dart';
import 'lan_channel.dart';

/// 车机渲染端口：play/pause/seek 映射到原生解码推流服务（LanAudioService）。
/// 车机是唯一渲染端，本机不发声；位置/时长/播放态由原生事件回推。
class LanPlayerPort implements AudioPlayerPort {
  LanPlayerPort() {
    LanChannel.instance.addListener(_onNative);
  }

  final _positionCtl = StreamController<Duration>.broadcast();
  final _bufferedCtl = StreamController<Duration>.broadcast();
  final _durationCtl = StreamController<Duration?>.broadcast();
  final _playingCtl = StreamController<bool>.broadcast();
  final _completionCtl = StreamController<PlayerIdleReason>.broadcast();

  int _durationMs = 0;
  int _positionMs = 0;
  bool _playing = false;

  void _onNative(String method, dynamic args) {
    switch (method) {
      case 'duration':
        _durationMs = (args as num?)?.toInt() ?? 0;
        _durationCtl.add(Duration(milliseconds: _durationMs));
      case 'position':
        _positionMs = (args as num?)?.toInt() ?? 0;
        final d = Duration(milliseconds: _positionMs);
        _positionCtl.add(d);
        _bufferedCtl.add(d);
      case 'playing':
        _playing = args as bool? ?? false;
        _playingCtl.add(_playing);
      case 'completed':
        _playing = false;
        _playingCtl.add(false);
        _completionCtl.add(PlayerIdleReason.completed);
      case 'error':
        _completionCtl.add(PlayerIdleReason.error);
      default:
        break;
    }
  }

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
  Future<void> playUrl(
    String url, {
    Map<String, String>? headers,
    bool play = true,
    double speed = 1.0,
  }) async {
    _durationMs = 0;
    _positionMs = 0;
    await LanChannel.instance.invoke<dynamic>('load', {
      'source': url,
      'headers': headers ?? const <String, String>{},
      'play': play,
    });
    if (speed != 1.0) {
      debugPrint('[lan-port] speed=$speed not supported by car renderer, ignored');
    }
  }

  @override
  Future<void> play() async {
    await LanChannel.instance.invoke<dynamic>('play');
    _playing = true;
    _playingCtl.add(true);
  }

  @override
  Future<void> pause() async {
    await LanChannel.instance.invoke<dynamic>('pause');
    _playing = false;
    _playingCtl.add(false);
  }

  @override
  Future<void> stop() async {
    await LanChannel.instance.invoke<dynamic>('stop');
    _playing = false;
    _playingCtl.add(false);
  }

  @override
  Future<void> seek(Duration position) async {
    _positionMs = position.inMilliseconds;
    _positionCtl.add(position);
    await LanChannel.instance.invoke<dynamic>('seek', position.inMilliseconds);
  }

  @override
  Future<void> setSpeed(double speed) async {}

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> dispose() async {
    LanChannel.instance.removeListener(_onNative);
    await _positionCtl.close();
    await _bufferedCtl.close();
    await _durationCtl.close();
    await _playingCtl.close();
    await _completionCtl.close();
  }
}
