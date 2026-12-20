import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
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
    this.serverId = '',
    this.serverName = '',
    this.pairedCount = 0,
    this.autoAccept = true,
  });

  final bool serverRunning;
  final bool carConnected;
  final String carDevice;
  final String token;
  final bool testTone;
  final String lastError;
  /// 本机身份（车机按它记配对）
  final String serverId;
  /// 本机展示名（车机弹窗里显示）
  final String serverName;
  final int pairedCount;
  /// 是否自动接受新车机配对（关掉后车机弹框确认会失败）
  final bool autoAccept;

  LanSessionState copyWith({
    bool? serverRunning,
    bool? carConnected,
    String? carDevice,
    String? token,
    bool? testTone,
    String? lastError,
    String? serverId,
    String? serverName,
    int? pairedCount,
    bool? autoAccept,
  }) =>
      LanSessionState(
        serverRunning: serverRunning ?? this.serverRunning,
        carConnected: carConnected ?? this.carConnected,
        carDevice: carDevice ?? this.carDevice,
        token: token ?? this.token,
        testTone: testTone ?? this.testTone,
        lastError: lastError ?? this.lastError,
        serverId: serverId ?? this.serverId,
        serverName: serverName ?? this.serverName,
        pairedCount: pairedCount ?? this.pairedCount,
        autoAccept: autoAccept ?? this.autoAccept,
      );
}

final lanSessionProvider =
    NotifierProvider<LanSessionController, LanSessionState>(
  LanSessionController.new,
);

class LanSessionController extends Notifier<LanSessionState> {
  /// 2：免 token 配对（车机弹框确认后双方各存 secret）
  static const _proto = 2;
  static const _ctlPort = 9527;
  static const _audioPort = 9528;
  /// UDP 发现端口：车机广播 overtone.discover，本机单播应答
  static const _discoverPort = 9529;

  LanPlayerPort? _lanPort;

  HttpServer? _server;
  RawDatagramSocket? _discovery;
  WebSocket? _car;
  StreamSubscription<dynamic>? _carSub;
  Timer? _pingTimer;
  Timer? _pongWatch;
  Timer? _posTimer;
  // 位置同步改为事件驱动为主：播放/暂停、seek 跳变时立即推 position；
  // 20s 低频兜底仅防状态漂移。播放中车机用本地硬件时钟（AudioTrack
  // timestamp）自驱推进，手机 position 只在暂停/未起播时才用于对齐，
  // 故无需每秒轮询（心跳由独立 ping/pong 负责，与 position 无关）。
  static const _posFallbackInterval = Duration(seconds: 20);
  /// seek 跳变判定阈值：实际位置与「上次位置 + 播放期间墙钟推进」偏差超此值
  static const _seekJumpThresholdMs = 1500;
  int _trackedPosMs = 0;
  DateTime? _trackedPosAt;
  bool _trackedPlaying = false;
  bool _posListenerAttached = false;
  DateTime _lastPong = DateTime.now();
  int _seq = 0;
  String? _nonce;
  bool _started = false;
  /// 掉线时自动暂停过播放，重连后回到断点继续。
  bool _resumeAfterCarLoss = false;

  /// 车机按 serverId 记配对，本机按 clientId 记 secret。
  final Map<String, String> _pairs = <String, String>{};
  String _serverId = '';
  String _serverName = '泛音';
  bool _autoAccept = true;

  /// 当前车机可渲染的最大声道数（hello/pair_req 的 caps 上报，缺省 2 = 只认立体声，
  /// 手机端多声道源会先降混）。掉线时重置，避免串到下一台设备。
  int _peerMaxCh = 2;

  @override
  LanSessionState build() {
    // PlayerController 状态变化 → 推送 metadata/cover 给已连接车机
    ref.listen(playerControllerProvider, (prev, next) {
      if (!_carConnected) return;
      final trackChanged = prev?.current?.identityKey != next.current?.identityKey ||
          prev?.durationMs != next.durationMs ||
          prev?.lyricsStatus != next.lyricsStatus;
      // 切歌 metadata 已含 positionMs+playing，无需再推 position
      if (trackChanged) {
        _resetPosTracker();
        _pushMetadata();
        return;
      }
      // 播放/暂停（及 loading/error 等 display）状态变化立即推 position，
      // 这是去掉每秒轮询后的主同步点，保证两端 playing 不不一致。
      final playingChanged = prev?.isPlaying != next.isPlaying ||
          prev?.display != next.display;
      if (playingChanged) {
        _resetPosTracker();
        _pushPosition();
      }
    });
    // seek 事件：监听 position 跳变，偏离正常推进预期超阈值时推一次 position
    final posNotifier = ref.read(playerControllerProvider.notifier).position;
    if (!_posListenerAttached) {
      posNotifier.addListener(_onPositionChanged);
      _posListenerAttached = true;
    }
    ref.onDispose(() {
      if (_posListenerAttached) {
        posNotifier.removeListener(_onPositionChanged);
        _posListenerAttached = false;
      }
      _teardown();
    });
    // native 侧先发现音频链路断了（无线闪断没有 FIN），同步把手机播放停掉
    LanChannel.instance.addListener(_onNativeEvent);
    return const LanSessionState();
  }

  void _onNativeEvent(String method, dynamic args) {
    if (method == 'car_lost') _pauseForCarLoss('native audio socket closed');
  }

  /// 车机掉线：手机停止播放（停在当前位置），并标记重连后从断点续播。
  void _pauseForCarLoss(String why) {
    final player = ref.read(playerControllerProvider);
    if (!player.isPlaying) return;
    debugPrint('[lan-ctl] pause playback: car lost ($why)');
    _resumeAfterCarLoss = true;
    ref.read(playerControllerProvider.notifier).togglePlay();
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
      await _ensureToken(); // 旧协议兼容用
      await _ensureIdentity();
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
      await _startDiscovery();
      final ips = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
        includeLinkLocal: false,
      );
      debugPrint('[lan-ctl] server on :$_ctlPort id=$_serverId name=$_serverName '
          'paired=${_pairs.length} autoAccept=$_autoAccept '
          'ips=${ips.expand((e) => e.addresses).map((a) => a.address).join(",")}');
    } catch (e) {
      debugPrint('[lan-ctl] start failed: $e');
      state = state.copyWith(serverRunning: false, lastError: '$e');
      _started = false;
    }
  }

  /// 本机身份与配对表：serverId 首次生成后固定，pairs 是 clientId → secret。
  Future<void> _ensureIdentity() async {
    final ch = LanChannel.instance;

    var sid = await ch.invoke<String>('getServerId') ?? '';
    if (sid.isEmpty) {
      sid = sha256
          .convert(utf8.encode(
              '${DateTime.now().microsecondsSinceEpoch}-${DateTime.now().hashCode}'))
          .toString()
          .substring(0, 16);
      await ch.invoke('setServerId', sid);
      debugPrint('[lan-ctl] serverId generated: $sid');
    }
    _serverId = sid;

    try {
      final name = await ch.invoke<String>('getDeviceName');
      if (name != null && name.isNotEmpty) _serverName = name;
    } catch (_) {}

    try {
      final raw = await ch.invoke<String>('getPairs');
      if (raw != null && raw.isNotEmpty) {
        final m = jsonDecode(raw);
        if (m is Map) {
          _pairs
            ..clear()
            ..addAll(m.map((k, v) => MapEntry(k.toString(), v.toString())));
        }
      }
    } catch (e) {
      debugPrint('[lan-ctl] load pairs failed: $e');
    }

    try {
      _autoAccept = await ch.invoke<bool>('getAutoAccept') ?? true;
    } catch (_) {}

    state = state.copyWith(
      serverId: _serverId,
      serverName: _serverName,
      pairedCount: _pairs.length,
      autoAccept: _autoAccept,
    );
  }

  Future<void> _savePairs() async {
    try {
      await LanChannel.instance.invoke('setPairs', jsonEncode(_pairs));
    } catch (e) {
      debugPrint('[lan-ctl] save pairs failed: $e');
    }
    state = state.copyWith(pairedCount: _pairs.length);
  }

  /// 解除某台车机的配对（车机侧下次会重新弹框确认）。
  Future<void> removePair(String clientId) async {
    _pairs.remove(clientId);
    await _savePairs();
  }

  Future<void> setAutoAccept(bool v) async {
    _autoAccept = v;
    state = state.copyWith(autoAccept: v);
    await LanChannel.instance.invoke('setAutoAccept', v);
  }

  // ---- UDP 发现应答 ----

  Future<void> _startDiscovery() async {
    if (_discovery != null) return;
    try {
      final s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, _discoverPort);
      s.broadcastEnabled = true;
      s.listen((event) {
        if (event != RawSocketEvent.read) return;
        final dg = s.receive();
        if (dg == null) return;
        try {
          final msg = jsonDecode(utf8.decode(dg.data));
          if (msg is! Map || msg['t'] != 'overtone.discover') return;
          final reply = jsonEncode({
            't': 'overtone.here',
            'proto': _proto,
            'serverId': _serverId,
            'name': _serverName,
            'ctlPort': _ctlPort,
          });
          s.send(utf8.encode(reply), dg.address, dg.port);
          debugPrint('[lan-ctl] discover from ${dg.address.address}, replied');
        } catch (e) {
          debugPrint('[lan-ctl] bad discover packet: $e');
        }
      });
      _discovery = s;
      debugPrint('[lan-ctl] discovery listening on :$_discoverPort');
    } catch (e) {
      debugPrint('[lan-ctl] discovery bind failed: $e');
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
    _send('challenge', {
      'nonce': _nonce,
      'proto': _proto,
      'serverId': _serverId,
      'name': _serverName,
    });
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
    _peerMaxCh = 2;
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
      _pauseForCarLoss('ws closed');
    }
    await _dropCar();
  }

  Future<void> _teardown() async {
    LanChannel.instance.removeListener(_onNativeEvent);
    await _dropCar();
    _discovery?.close();
    _discovery = null;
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
      case 'pair_req':
        await _onPairReq(data);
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
            'trackKey': src,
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
    final proto = (data['proto'] as num?)?.toInt() ?? 1;
    final hash = data['tokenHash'] as String? ?? '';

    String expect;
    if (proto >= 2) {
      // v2：clientId 对应的 per-car secret
      final cid = data['clientId'] as String? ?? '';
      final secret = _pairs[cid];
      if (secret == null || secret.isEmpty) {
        debugPrint('[lan-ctl] hello from unpaired client: $cid');
        _send('hello_nak', {'reason': 'not_paired'});
        await _onCarGone();
        return;
      }
      expect = sha256.convert(utf8.encode('$secret$_nonce')).toString();
    } else {
      // v1 兼容：全局 token
      expect = sha256.convert(utf8.encode('${state.token}$_nonce')).toString();
    }

    if (hash != expect) {
      debugPrint('[lan-ctl] auth failed');
      _send('hello_nak', {'reason': 'auth'});
      await _onCarGone();
      return;
    }
    _peerMaxCh = _maxChFromCaps(data['caps']);
    await _becomeReady(data['device'] as String? ?? 'car', ack: true);
  }

  /// 车机 caps 里的声道能力："ch8" > "ch6" > 缺省 2。未知条目忽略。
  int _maxChFromCaps(dynamic caps) {
    int maxCh = 2;
    if (caps is List) {
      for (final c in caps) {
        final s = c.toString();
        if (s == 'ch8') {
          maxCh = maxCh < 8 ? 8 : maxCh;
        } else if (s == 'ch6') {
          maxCh = maxCh < 6 ? 6 : maxCh;
        }
      }
    }
    debugPrint('[lan-ctl] peer caps=$caps → maxCh=$maxCh');
    return maxCh;
  }

  /// 车机首次连接请求配对：默认自动接受（热点场景无人值守），
  /// 关掉「自动接受新设备」后会回 pair_nak，车机侧显示失败。
  Future<void> _onPairReq(Map<String, dynamic> data) async {
    final cid = data['clientId'] as String? ?? '';
    final name = data['name'] as String? ?? '车机';
    if (cid.isEmpty) {
      _send('pair_nak', {'reason': 'bad_client'});
      await _onCarGone();
      return;
    }
    if (!_autoAccept) {
      debugPrint('[lan-ctl] pair_req rejected (auto accept off): $name');
      _send('pair_nak', {'reason': 'auto_accept_off'});
      await _onCarGone();
      return;
    }
    final secret = _randomSecret();
    _pairs[cid] = secret;
    await _savePairs();
    _send('pair_ok', {
      'proto': _proto,
      'serverId': _serverId,
      'name': _serverName,
      'secret': secret,
      'audioPort': _audioPort,
    });
    debugPrint('[lan-ctl] paired with $name ($cid)');
    _peerMaxCh = _maxChFromCaps(data['caps']);
    await _becomeReady(name, ack: false);
  }

  String _randomSecret() {
    final r = Random.secure();
    return List<int>.generate(16, (_) => r.nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  /// 认证通过后的统一入口：挂车机渲染端口、开音频通道、起心跳。
  Future<void> _becomeReady(String device, {required bool ack}) async {
    // 先把协商好的声道能力交给 native：解码推流按它决定直推还是降混（必须在 load 前）
    await LanChannel.instance.invoke('setPeerMaxChannels', {'ch': _peerMaxCh});
    // 先把 LanPlayerPort 挂进引擎路由（下一次加载切车机渲染）
    globalRouting?.setLan(_lanPort ??= LanPlayerPort());
    await LanChannel.instance.invoke('setSessionActive', true);
    if (ack) {
      _send('hello_ack', {
        'proto': _proto,
        'device': 'overtone',
        'audioPort': _audioPort,
        'serverId': _serverId,
        'name': _serverName,
      });
    }
    state = state.copyWith(carConnected: true, carDevice: device);
    debugPrint('[lan-ctl] car connected: $device');
    // 曲目/进度的唯一权威是 Dart 的 PlayerController.current。每次握手成功都按当前曲目
    // 重新对齐 native 解码轴：不管路由此前是否已经是 LAN、也不管此刻是否在播。
    // 否则“断开期间手机切了歌”时，车机元数据来自 Dart、PCM 却还是 native 里那条旧曲目。
    final routing = globalRouting;
    final lanPort = _lanPort;
    final player = ref.read(playerControllerProvider);
    Future<void>? align;
    if (routing != null && lanPort != null && player.current != null) {
      final cur = player.current!;
      debugPrint(
          '[lan-ctl] align on ready: reload "${cur.name}" '
          '@${player.positionMs}ms '
          'playing=${player.isPlaying}');
      align = ref
          .read(playerControllerProvider.notifier)
          .reloadCurrentForLanTakeover()
          .catchError((Object e) {
        debugPrint('[lan-ctl] align reload failed: $e');
      });
      unawaited(align);
    }

    void resumePlayback() {
      // 等车机建好 AudioTrack 管线再恢复，避免一上来就 underrun
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        try {
          final p = ref.read(playerControllerProvider);
          if (!p.isPlaying && p.current != null) {
            debugPrint('[lan-ctl] resume playback from breakpoint');
            ref.read(playerControllerProvider.notifier).togglePlay();
          }
        } catch (_) {}
      });
    }

    if (_resumeAfterCarLoss) {
      _resumeAfterCarLoss = false;
      if (align != null) {
        // 必须在对齐 load 完成之后再恢复：load 期间 isPlaying 一定是 false，
        // 提前 togglePlay 会和随后的 load 互相打断，最后停在暂停态（车机 flush at 0）。
        unawaited(align.then((_) => resumePlayback()).catchError((Object e) {
          debugPrint('[lan-ctl] resume after align failed: $e');
        }));
      } else {
        resumePlayback();
      }
    }
    _lastPong = DateTime.now();
    _pingTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_carConnected) _send('ping', {});
    });
    // 后台/息屏时 Dart 定时器会被系统延迟数秒到十几秒，老阈值 12s 一次卡顿就误判掉线；
    // 放宽到 35s：≤20s 的单次卡顿只耗掉容忍窗口不触发断开，真掉线时最迟 ~40s（阈值+检查间隔）
    // 仍沿用 _onCarGone → 暂停 → 重连续播。收到 ping/pong 时 _lastPong 已清零（见消息分发）。
    _pongWatch = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_carConnected &&
          DateTime.now().difference(_lastPong) > const Duration(seconds: 35)) {
        debugPrint('[lan-ctl] heartbeat timeout, dropping car');
        _onCarGone();
      }
    });
    _resetPosTracker();
    _posTimer = Timer.periodic(_posFallbackInterval, (_) {
      _pushPosition();
    });
  }

  /// 记录 position 跟踪基线（seek 跳变检测的上次值/墙钟/播放态）。
  void _resetPosTracker([int? posMs, DateTime? at]) {
    try {
      _trackedPosMs =
          posMs ?? ref.read(playerControllerProvider.notifier).position.value;
      _trackedPlaying = ref.read(playerControllerProvider).isPlaying;
    } catch (_) {
      _trackedPosMs = posMs ?? 0;
      _trackedPlaying = false;
    }
    _trackedPosAt = at ?? DateTime.now();
  }

  /// position 变化回调：与预期推进（暂停不推进、播放按墙钟推进）偏差
  /// 超过 [_seekJumpThresholdMs] 判定为 seek/缓冲追赶，立即推 position
  /// 让车机对齐；正常推进（哪怕是 400ms 步进的更新）不触发。
  void _onPositionChanged() {
    final controller = ref.read(playerControllerProvider.notifier);
    final cur = controller.position.value;
    final now = DateTime.now();
    final at = _trackedPosAt;
    if (at != null && _carConnected) {
      final elapsed = now.difference(at).inMilliseconds;
      final expected = _trackedPosMs + (_trackedPlaying ? elapsed : 0);
      if ((cur - expected).abs() > _seekJumpThresholdMs) {
        debugPrint('[lan-ctl] position jump $cur (expected $expected), pushing');
        _resetPosTracker(cur, now);
        _pushPosition();
        return;
      }
    }
    _resetPosTracker(cur, now);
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
    _pushPosition(); // 立即让车机知道播放态变化，不等兜底周期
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
