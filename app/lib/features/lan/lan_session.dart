import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cache/cover_cache.dart';
import '../../core/models/track.dart';
import '../../core/platform.dart';
import '../player/player_controller.dart';
import 'lan_channel.dart';
import 'lan_player_port.dart';
import 'routing_audio_port.dart';

/// 手机-车机 LAN 音频互联（docs/14）控制通道：WS 9527 JSON 服务端。
/// 音频通道 TCP 9528 在原生 [LanAudioService]（com.kugo.kugo.lan）。
class LanSessionState {
  const LanSessionState({
    this.serverRunning = false,
    this.carConnected = false,
    this.carDevice = '',
    this.token = '',
    this.testTone = false,
    this.lastError = '',
  });

  final bool serverRunning;
  final bool carConnected;
  final String carDevice;
  final String token;
  final bool testTone;
  final String lastError;

  LanSessionState copyWith({
    bool? serverRunning,
    bool? carConnected,
    String? carDevice,
    String? token,
    bool? testTone,
    String? lastError,
  }) =>
      LanSessionState(
        serverRunning: serverRunning ?? this.serverRunning,
        carConnected: carConnected ?? this.carConnected,
        carDevice: carDevice ?? this.carDevice,
        token: token ?? this.token,
        testTone: testTone ?? this.testTone,
        lastError: lastError ?? this.lastError,
      );
}

final lanSessionProvider =
    NotifierProvider<LanSessionController, LanSessionState>(
  LanSessionController.new,
);

class LanSessionController extends Notifier<LanSessionState> {
  static const _proto = 1;
  static const _ctlPort = 9527;
  static const _audioPort = 9528;

  LanPlayerPort? _lanPort;

  HttpServer? _server;
  WebSocket? _car;
  StreamSubscription<dynamic>? _carSub;
  Timer? _pingTimer;
  Timer? _pongWatch;
  Timer? _posTimer;
  DateTime _lastPong = DateTime.now();
  int _seq = 0;
  String? _nonce;
  bool _started = false;

  @override
  LanSessionState build() {
    // PlayerController 状态变化 → 推送 metadata/cover 给已连接车机
    ref.listen(playerControllerProvider, (prev, next) {
      if (!_carConnected) return;
      final trackChanged = prev?.current?.identityKey != next.current?.identityKey ||
          prev?.durationMs != next.durationMs ||
          prev?.lyricsStatus != next.lyricsStatus;
      if (trackChanged) _pushMetadata();
    });
    ref.onDispose(_teardown);
    return const LanSessionState();
  }

  bool get _carConnected {
    final ws = _car;
    return ws != null && ws.readyState == WebSocket.open;
  }

  /// 应用启动时调用一次（main.dart）。幂等。
  Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      await _ensureToken();
      await LanChannel.instance.invoke('start');
      _server = await HttpServer.bind(InternetAddress.anyIPv4, _ctlPort);
      _server!.listen((req) async {
        try {
          if (WebSocketTransformer.isUpgradeRequest(req)) {
            final ws = await WebSocketTransformer.upgrade(req);
            _onCar(ws);
          } else {
            req.response.statusCode = HttpStatus.badRequest;
            await req.response.close();
          }
        } catch (e) {
          debugPrint('[lan-ctl] upgrade failed: $e');
          try { req.response.statusCode = HttpStatus.internalServerError; await req.response.close(); } catch (_) {}
        }
      });
      state = state.copyWith(serverRunning: true, lastError: '');
      final ips = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
        includeLinkLocal: false,
      );
      debugPrint('[lan-ctl] server on :$_ctlPort token=${state.token} '
          'ips=${ips.expand((e) => e.addresses).map((a) => a.address).join(",")}');
    } catch (e) {
      debugPrint('[lan-ctl] start failed: $e');
      state = state.copyWith(serverRunning: false, lastError: '$e');
      _started = false;
    }
  }

  Future<void> _ensureToken() async {
    if (state.token.isNotEmpty) return;
    // token 存 native SharedPreferences——shared_preferences 插件在联调环境
    // 出现过 setString 不落盘的情况（旧 key 都在、新 key 消失），native 侧可靠。
    var token = await LanChannel.instance.invoke<String>('getToken');
    if (token == null || token.isEmpty) {
      final rnd = DateTime.now().microsecondsSinceEpoch.toRadixString(16) +
          (DateTime.now().hashCode.toRadixString(16));
      token = sha256.convert(utf8.encode(rnd)).toString().substring(0, 32);
      await LanChannel.instance.invoke('setToken', token);
      debugPrint('[lan-ctl] token generated: $token');
    }
    state = state.copyWith(token: token);
  }

  // ---- WS 会话 ----

  Future<void> _onCar(WebSocket ws) async {
    // 只允许一台车机；新连接顶替旧连接
    await _dropCar();
    _car = ws;
    _nonce = DateTime.now().microsecondsSinceEpoch.toRadixString(16) +
        (DateTime.now().hashCode.toRadixString(16));
    _send('challenge', {'nonce': _nonce});
    debugPrint('[lan-ctl] car socket open, challenge sent');
    _carSub = ws.listen((data) {
      try {
        if (data is List<int>) return; // 车机不发 binary，忽略
        if (data is String) _dispatch(jsonDecode(data) as Map<String, dynamic>);
      } catch (e) {
        debugPrint('[lan-ctl] bad message: $e');
      }
    }, onDone: _onCarGone, onError: (_) => _onCarGone);
  }

  Future<void> _dropCar() async {
    _carSub?.cancel();
    _carSub = null;
    _pingTimer?.cancel();
    _pongWatch?.cancel();
    _posTimer?.cancel();
    try { await _car?.close(); } catch (_) {}
    _car = null;
    if (state.carConnected || state.carDevice.isNotEmpty) {
      state = state.copyWith(carConnected: false, carDevice: '');
      globalRouting?.setLan(null);
      await LanChannel.instance.invoke('setSessionActive', false);
    }
  }

  Future<void> _onCarGone() async {
    if (!state.carConnected) {
      // 握手失败断开也算 gone；只有真正连接过才打日志
      if (_car != null) debugPrint('[lan-ctl] car socket closed (handshake)');
    } else {
      debugPrint('[lan-ctl] car disconnected');
    }
    await _dropCar();
  }

  Future<void> _teardown() async {
    await _dropCar();
    _server?.close();
    _server = null;
    _started = false;
  }

  Future<void> _dispatch(Map<String, dynamic> msg) async {
    final type = msg['type'] as String?;
    final data = (msg['data'] as Map?)?.cast<String, dynamic>() ?? const {};
    switch (type) {
      case 'hello':
        await _onHello(data);
      case 'snapshot_req':
        if (_carConnected) _sendSnapshot();
      case 'ping':
        _lastPong = DateTime.now();
        _send('pong', {});
      case 'pong':
        _lastPong = DateTime.now();
      case 'cmd.play':
        _playerCmdPlay(true);
      case 'cmd.pause':
        _playerCmdPlay(false);
      case 'cmd.next':
        unawaited(ref.read(playerControllerProvider.notifier).next());
      case 'cmd.prev':
        unawaited(ref.read(playerControllerProvider.notifier).previous());
      case 'cmd.seek':
        final ms = (data['positionMs'] as num?)?.toInt() ?? 0;
        ref.read(playerControllerProvider.notifier).seekTo(ms);
      case 'cmd.test_tone':
        // 调试：车机互联页触发手机端正弦测试源（docs/14 P0 验收路径）
        unawaited(setTestTone((data['on'] as bool?) ?? false));
      case 'cmd.load_media':
        // 调试（docs/14 P1/P3）：加载本地文件走 MediaExtractor+MediaCodec 解码推流，
        // 验证真实解码管线与歌词时钟（公司网不通音源 CDN 时的替代验收路径）。
        // data: {source, title?, durationMs?, lyrics?: [{t, x}]}
        final src = data['source'] as String? ?? '';
        if (src.isNotEmpty) {
          await LanChannel.instance.invoke('load', {
            'source': src,
            'headers': const <String, String>{},
            'play': true,
          });
          final lyrics = (data['lyrics'] as List?)
              ?.map((l) => (l as Map).map((k, v) => MapEntry(k.toString(), v)))
              .toList();
          _send('metadata', {
            'title': data['title'] ?? src.split('/').last,
            'artist': 'LAN 调试音源',
            'album': '',
            'durationMs': data['durationMs'] ?? 0,
            'lyricsFmt': 'lines',
            'lyrics': lyrics ?? const [],
            'coverId': '',
            'positionMs': 0,
            'playing': true,
          });
        }
      default:
        debugPrint('[lan-ctl] unknown msg $type');
    }
  }

  Future<void> _onHello(Map<String, dynamic> data) async {
    if ((data['proto'] as num?)?.toInt() != _proto) {
      _send('hello_nak', {'reason': 'proto mismatch'});
      await _onCarGone();
      return;
    }
    final hash = data['tokenHash'] as String? ?? '';
    final expect = sha256.convert(utf8.encode('${state.token}$_nonce')).toString();
    if (hash != expect) {
      debugPrint('[lan-ctl] auth failed');
      _send('hello_nak', {'reason': 'auth'});
      await _onCarGone();
      return;
    }
    // 先把 LanPlayerPort 挂进引擎路由（下一次加载切车机渲染），打开音频通道
    // 准入，再回 hello_ack（避免车机抢先连 TCP 被拒）
    globalRouting?.setLan(_lanPort ??= LanPlayerPort());
    await LanChannel.instance.invoke('setSessionActive', true);
    _send('hello_ack', {
      'proto': _proto,
      'device': 'overtone',
      'audioPort': _audioPort,
    });
    state = state.copyWith(
      carConnected: true,
      carDevice: data['device'] as String? ?? 'car',
    );
    debugPrint('[lan-ctl] car connected: ${state.carDevice}');
    _lastPong = DateTime.now();
    _pingTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_carConnected) _send('ping', {});
    });
    _pongWatch = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_carConnected &&
          DateTime.now().difference(_lastPong) > const Duration(seconds: 12)) {
        debugPrint('[lan-ctl] heartbeat timeout, dropping car');
        _onCarGone();
      }
    });
    _posTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _pushPosition();
    });
  }

  void _playerCmdPlay(bool play) {
    final player = ref.read(playerControllerProvider);
    final playing = player.isPlaying;
    if (play == playing) return;
    ref.read(playerControllerProvider.notifier).togglePlay();
  }

  // ---- 发送 ----

  void _send(String type, Map<String, dynamic> data) {
    final ws = _car;
    if (ws == null || ws.readyState != WebSocket.open) return;
    _seq++;
    try {
      ws.add(jsonEncode({'type': type, 'seq': _seq, 'ts': DateTime.now().millisecondsSinceEpoch, 'data': data}));
    } catch (e) {
      debugPrint('[lan-ctl] send $type failed: $e');
    }
  }

  Future<void> _pushPosition() async {
    final controller = ref.read(playerControllerProvider.notifier);
    // 车机该不该出声由原生推流服务决定（测试音/本地媒体都不经 PlayerController），
    // PlayerController 状态仅作 native 不可用时的 fallback
    final native = await _nativePlaying();
    final player = ref.read(playerControllerProvider);
    _send('position', {
      'positionMs': controller.position.value,
      'playing': native ?? player.isPlaying,
    });
  }

  Future<bool?> _nativePlaying() async {
    try {
      final st = await LanChannel.instance.invoke<Map<dynamic, dynamic>>('getState');
      return st?['playing'] as bool?;
    } catch (_) {
      return null;
    }
  }

  List<Map<String, dynamic>> _encodeLyrics(List<LyricLine> lines) {
    return lines.map((l) {
      final m = <String, dynamic>{'t': l.timeMs, 'x': l.text};
      if (l.endMs != null) m['e'] = l.endMs;
      if (l.chars.isNotEmpty) {
        m['c'] = l.chars.map((c) => [c.startMs, c.endMs, c.text]).toList();
      }
      return m;
    }).toList();
  }

  /// 当前曲目元数据（含逐字/逐行歌词），换歌/歌词到位时推送。
  Future<void> _pushMetadata() async {
    final controller = ref.read(playerControllerProvider.notifier);
    final player = ref.read(playerControllerProvider);
    final track = player.current;
    if (track == null) return;
    _send('metadata', {
      'title': track.name,
      'artist': track.artist,
      'album': track.album,
      'durationMs': player.durationMs,
      'lyricsFmt': player.lyrics.any((l) => l.chars.isNotEmpty) ? 'chars' : 'lines',
      'lyrics': _encodeLyrics(player.lyrics),
      'coverId': _coverId(track.coverUrl),
      'positionMs': controller.position.value,
      'playing': player.isPlaying,
    });
    await _pushCover(track.coverUrl);
  }

  void _sendSnapshot() {
    final controller = ref.read(playerControllerProvider.notifier);
    final player = ref.read(playerControllerProvider);
    final track = player.current;
    if (track == null) {
      _send('snapshot', {'empty': true});
      return;
    }
    _send('snapshot', {
      'title': track.name,
      'artist': track.artist,
      'album': track.album,
      'durationMs': player.durationMs,
      'lyricsFmt': player.lyrics.any((l) => l.chars.isNotEmpty) ? 'chars' : 'lines',
      'lyrics': _encodeLyrics(player.lyrics),
      'coverId': _coverId(track.coverUrl),
      'positionMs': controller.position.value,
      'playing': player.isPlaying,
    });
    unawaited(_pushCover(track.coverUrl));
  }

  Future<void> _pushCover(String? url) async {
    if (url == null || url.isEmpty || !_carConnected) return;
    try {
      final bytes = await CoverCache.instance.get(url);
      if (bytes == null || bytes.isEmpty || !_carConnected) return;
      final head = BytesBuilder();
      final len = ByteData(4)..setUint32(0, bytes.length, Endian.big);
      head.add([0x01]);
      head.add(len.buffer.asUint8List());
      head.add(bytes);
      _car?.add(head.toBytes());
      debugPrint('[lan-ctl] cover sent ${bytes.length}B');
    } catch (e) {
      debugPrint('[lan-ctl] cover fetch failed: $e');
    }
  }

  String _coverId(String? url) =>
      url == null || url.isEmpty ? '' : md5.convert(utf8.encode(url)).toString();

  // ---- 调试入口（车机互联页 / 测试）----

  Future<void> setTestTone(bool on, {double freq = 440}) async {
    state = state.copyWith(testTone: on);
    _pushPosition(); // 立即让车机知道播放态变化，不等 1s 周期
    try {
      await LanChannel.instance.invoke('testTone', {'on': on, 'freq': freq});
    } catch (e) {
      debugPrint('[lan-ctl] testTone failed: $e');
    }
  }

  /// 供调试页读取原生状态。
  static Future<dynamic> channelInvoke(String method, [dynamic args]) =>
      LanChannel.instance.invoke(method, args);
}

bool get lanSupported => !isDesktopPlatform;
