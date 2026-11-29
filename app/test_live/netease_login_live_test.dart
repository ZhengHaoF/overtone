// 登录态门控口实测：simiArtist / 心动模式 / 日推负反馈 / 动态封面 / 不喜欢列表。
//
// 用法（二选一）：
//   1) 有 cookie：NETEASE_COOKIE="MUSIC_U=...; __csrf=..." flutter test test_live/netease_login_live_test.dart
//   2) 没有 cookie：直接跑，会创建扫码会话并把二维码写成 .tmp_login_qr.png/.txt，
//      手机网易云 App 扫码确认后自动继续（默认等 4 分钟）。
//
// 放 test_live/ 而非 test/：默认 `flutter test` 不会跑它。
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/core/api/netease/netease_client.dart';
import 'package:overtone/core/api/netease/netease_mappers.dart';
import 'package:overtone/core/models/track.dart';
import 'package:overtone/core/source/music_platform.dart';
import 'package:overtone/data/sources/netease/netease_source.dart';
import 'package:overtone/core/api/netease/netease_endpoints.dart';
import 'package:qr/qr.dart';

// 相对包根（flutter test 的 cwd 就是 app/）。
const _qrPng = '.tmp_login_qr.png';
const _qrTxt = '.tmp_login_qr.txt';
const _sessionJson = '.tmp_login_session.json';

/// 写出可扫码的二维码：PNG（走 dart:ui）为主，ASCII 文本兜底。
Future<void> _writeQr(String content) async {
  final qrImage = QrImage(
    QrCode.fromData(
      data: content,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    ),
  );
  final n = qrImage.moduleCount;
  const scale = 10;
  final size = (n * scale).toDouble();

  // ASCII 兜底：每个模块两格宽，保证方形。
  final sb = StringBuffer();
  for (var r = 0; r < n; r++) {
    for (var c = 0; c < n; c++) {
      sb.write(qrImage.isDark(r, c) ? '██' : '  ');
    }
    sb.writeln();
  }
  File(_qrTxt).writeAsStringSync(sb.toString());

  try {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size, size),
      Paint()..color = Colors.white,
    );
    final dark = Paint()..color = Colors.black;
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        if (!qrImage.isDark(r, c)) continue;
        canvas.drawRect(
          Rect.fromLTWH(
            c * scale.toDouble(),
            r * scale.toDouble(),
            scale.toDouble(),
            scale.toDouble(),
          ),
          dark,
        );
      }
    }
    final uiImage = await recorder.endRecording().toImage(n * scale, n * scale);
    final data = await uiImage.toByteData(format: ui.ImageByteFormat.png);
    if (data != null) {
      File(_qrPng).writeAsBytesSync(data.buffer.asUint8List());
      // ignore: avoid_print
      print('QR_PNG=${File(_qrPng).absolute.path}');
      // 自动弹到桌面（Windows），省得用户去翻目录。
      if (Platform.isWindows) {
        try {
          await Process.run('cmd', ['/c', 'start', '', File(_qrPng).absolute.path]);
        } catch (_) {}
      }
    }
  } catch (e) {
    // ignore: avoid_print
    print('QR_PNG=failed $e（用 txt 兜底）');
  }
  // ignore: avoid_print
  print('QR_TXT="$Directory.current.path/$_qrTxt"');
}

Map<String, String> _parseCookie(String raw) {
  final out = <String, String>{};
  for (final part in raw.split(';')) {
    final i = part.indexOf('=');
    if (i <= 0) continue;
    out[part.substring(0, i).trim()] = part.substring(i + 1).trim();
  }
  return out;
}

void main() {
  setUpAll(() => HttpOverrides.global = null);

  test('登录态门控口复跑', () async {
    final client = NeteaseClient();

    final seeded = Platform.environment['NETEASE_COOKIE'] ?? '';
    if (seeded.isNotEmpty) {
      client.seedCookies(_parseCookie(seeded));
      // ignore: avoid_print
      print('[login] seeded hasLogin=${client.hasLogin} '
          'keys=${client.cookies.keys.join(',')}');
      // 给了 cookie 就不应该再退到扫码：拿不到 MUSIC_U 直接失败。
      expect(
        client.hasLogin,
        isTrue,
        reason: 'NETEASE_COOKIE 里没有可用的 MUSIC_U',
      );
    }

    final step = Platform.environment['QR_STEP'] ?? 'auto';
    if (!client.hasLogin) {
      final stateFile = File(_sessionJson);
      NeteaseQrSession? session;

      // 两步式：create 只建会话 + 写二维码就退出，扫码时间不受命令阻塞影响。
      if (step == 'poll' && stateFile.existsSync()) {
        final m =
            jsonDecode(stateFile.readAsStringSync()) as Map<String, dynamic>;
        session = NeteaseQrSession(
          key: m['key'] as String,
          chainId: m['chainId'] as String,
          qrContent: m['qrContent'] as String,
        );
        // ignore: avoid_print
        print('[resume] key=${session.key} chainId=${session.chainId}');
      } else {
        session = await client.createQrSession();
        stateFile.writeAsStringSync(
          jsonEncode({
            'key': session.key,
            'chainId': session.chainId,
            'qrContent': session.qrContent,
            'createdAt': DateTime.now().toIso8601String(),
          }),
        );
        // ignore: avoid_print
        print('QR_URL=${session.qrContent}');
        await _writeQr(session.qrContent);
        // ignore: avoid_print
        print('QR_READY 扫 ${Directory.current.path}/$_qrPng，手机确认后回一句「扫好了」');
        if (step == 'create') {
          // ignore: avoid_print
          print('SESSION_SAVED=$_sessionJson');
          return;
        }
      }

      final window = int.tryParse(Platform.environment['QR_WINDOW_MIN'] ?? '') ??
          (step == 'poll' ? 8 : 4);
      final deadline = DateTime.now().add(Duration(minutes: window));
      var confirmed = false;
      while (DateTime.now().isBefore(deadline)) {
        final r = await client.pollQrLogin(session);
        // ignore: avoid_print
        print('[qr] code=${r.code} msg=${r.message}');
        if (r.code == 803) {
          confirmed = await client.confirmQrLogin(
            refreshToken: r.refreshToken,
            generation: session.generation,
          );
          // ignore: avoid_print
          print('[qr] confirm=$confirmed hasLogin=${client.hasLogin}');
          break;
        }
        if (r.code == 800) break;
        await Future<void>.delayed(const Duration(seconds: 2));
      }
      expect(confirmed && client.hasLogin, isTrue, reason: '扫码未完成或登录态未建立');
    }

    final codes = <String, int?>{};
    Future<void> run(String label, Future<String> Function() call) async {
      try {
        final raw = await call();
        codes[label] = NeteaseClient.bodyCode(raw);
        // ignore: avoid_print
        print('[$label] code=${codes[label]} len=${raw.length} '
            'raw=${raw.length > 160 ? '${raw.substring(0, 160)}…' : raw}');
      } catch (e) {
        codes[label] = -999;
        // ignore: avoid_print
        print('[$label] FAIL $e');
      }
    }

    await run('simiArtist', () => client.simiArtistsRaw(6452));
    await run(
      'intelligence',
      () => client.playmodeIntelligenceRaw(songId: 25906124, count: 3),
    );
    await run('recommendDislike', () => client.recommendDislikeRaw(25906124));
    await run('dynamicCover', () => client.songDynamicCoverRaw(25906124));
    await run('dislikeList', () => client.dislikeListRaw());
    await run('scrobble', () => client.scrobble(songId: 25906124, time: 30));

    // ignore: avoid_print
    print('[gated] $codes');
    // ignore: avoid_print
    print('[gated-json] ${jsonEncode(codes)}');

    for (final must in ['simiArtist', 'intelligence', 'dislikeList']) {
      expect(codes[must], isNot(301), reason: '$must 登录后仍 301');
    }
  }, timeout: const Timeout(Duration(minutes: 6)));

  test('心动模式：源层端到端（可用歌单 200 / 广场歌单 400 降级）', () async {
    final client = NeteaseClient();
    final seeded = Platform.environment['NETEASE_COOKIE'] ?? '';
    if (seeded.isNotEmpty) client.seedCookies(_parseCookie(seeded));
    expect(client.hasLogin, isTrue, reason: '需要登录态');

    final source = NeteaseSource(client: client);
    final seed = Track(
      id: '401723020',
      name: 'seed',
      artist: 'a',
      album: 'b',
      coverUrl: '',
      durationMs: 1000,
      platform: MusicPlatform.netease,
    );

    // 1) 受支持歌单：应拿到非空曲目，且字段完整。
    final tracks = await source.nextIntelligentTracks(
      seed: seed,
      playlistId: '2412580948',
      count: 3,
    );
    // ignore: avoid_print
    print('[intel-live] ok=${tracks.length} '
        '${tracks.take(3).map((t) => '${t.id}:${t.name}').join(' | ')}');
    expect(tracks, isNotEmpty);
    expect(tracks.first.id, isNotEmpty);
    expect(tracks.first.durationMs, greaterThan(0));
    expect(tracks.first.platform, MusicPlatform.netease);

    // 2) 广场歌单：服务端 400「不支持该歌单类型」→ 抛 SourceFailure（供 UI 降级）。
    Object? failure;
    try {
      await source.nextIntelligentTracks(
        seed: seed,
        playlistId: '24381616',
        count: 1,
      );
    } catch (e) {
      failure = e;
    }
    // ignore: avoid_print
    print('[intel-live] plazaFailure=${failure.runtimeType}');
    expect(failure, isNotNull, reason: '广场歌单应抛 SourceFailure 而不是静默空');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('心动模式参数探针', () async {
    final client = NeteaseClient();
    final seeded = Platform.environment['NETEASE_COOKIE'] ?? '';
    if (seeded.isNotEmpty) client.seedCookies(_parseCookie(seeded));

    const seed = 25906124;
    const playlistId = 24381616;

    Future<void> tryParams(String label, Map<String, dynamic> params) async {
      final raw = await client.callPlainApi(
        NeteaseEndpoints.playmodeIntelligence,
        params,
      );
      // ignore: avoid_print
      print('[$label] code=${NeteaseClient.bodyCode(raw)} '
          'raw=${raw.length > 130 ? '${raw.substring(0, 130)}…' : raw}');
    }

    await tryParams('A 原样(count=1)', {
      'songId': seed,
      'type': 'fromPlayOne',
      'playlistId': playlistId,
      'startMusicId': seed,
      'count': 1,
    });
    await tryParams('B count 字符串', {
      'songId': seed,
      'type': 'fromPlayOne',
      'playlistId': playlistId,
      'startMusicId': seed,
      'count': '3',
    });
    await tryParams('C playlistId=0', {
      'songId': seed,
      'type': 'fromPlayOne',
      'playlistId': 0,
      'startMusicId': seed,
      'count': 1,
    });
    await tryParams('D 不带 playlistId', {
      'songId': seed,
      'type': 'fromPlayOne',
      'startMusicId': seed,
      'count': 1,
    });
    await tryParams('E fromPlayList', {
      'songId': seed,
      'type': 'fromPlayList',
      'playlistId': playlistId,
      'startMusicId': seed,
      'count': 1,
    });
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('心动模式：用本人歌单收口', () async {
    final client = NeteaseClient();
    final seeded = Platform.environment['NETEASE_COOKIE'] ?? '';
    if (seeded.isNotEmpty) client.seedCookies(_parseCookie(seeded));

    final account = await client.accountRaw();
    final uid =
        int.tryParse(
          RegExp(r'"userId"\s*:\s*(\d+)').firstMatch(account)?.group(1) ?? '',
        ) ??
        0;
    // ignore: avoid_print
    print('[acct] uid=$uid');

    final lists = await client.userPlaylistsRaw(uid, limit: 10);
    final ids = RegExp(r'"id"\s*:\s*(\d+)')
        .allMatches(lists)
        .map((m) => int.parse(m.group(1)!))
        .toSet()
        .toList();
    // ignore: avoid_print
    print('[acct] candidatePlaylists=$ids');

    for (final pid in ids.take(4)) {
      final detail = await client.playlistDetailRaw(pid, n: 5, s: 8);
      final tracks = mapNeteasePlaylistTracks(detail);
      if (tracks.isEmpty) continue;
      final songId = int.tryParse(tracks.first.id) ?? 0;
      if (songId <= 0) continue;
      final raw = await client.callPlainApi(
        NeteaseEndpoints.playmodeIntelligence,
        {
          'songId': songId,
          'type': 'fromPlayOne',
          'playlistId': pid,
          'startMusicId': songId,
          'count': 1,
        },
      );
      final code = NeteaseClient.bodyCode(raw);
      // ignore: avoid_print
      print('[intel pid=$pid song=$songId] code=$code '
          'raw=${raw.length > 140 ? '${raw.substring(0, 140)}…' : raw}');
      if (code == 200) break;
    }
  }, timeout: const Timeout(Duration(minutes: 4)));
}