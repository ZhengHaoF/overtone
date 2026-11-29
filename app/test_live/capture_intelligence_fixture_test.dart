// P0 一次性抓取：把心动模式的真实响应落成 fixture（勿入 CI）。
//
// 用法：
//   NETEASE_COOKIE="MUSIC_U=..." flutter test test_live/capture_intelligence_fixture_test.dart
//
// 产出：test/fixtures/netease_intelligence.json（原始响应，含真实 songInfo）。
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/core/api/netease/netease_client.dart';

const _playlistId = 2412580948; // 「我喜欢的音乐」（实测可用的歌单上下文）
const _songId = 401723020; // 该歌单首曲（实测可用种子）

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

  test('抓取心动模式真实响应', () async {
    final client = NeteaseClient();
    final seeded = Platform.environment['NETEASE_COOKIE'] ?? '';
    expect(seeded, isNotEmpty, reason: '需要 NETEASE_COOKIE');
    client.seedCookies(_parseCookie(seeded));
    expect(client.hasLogin, isTrue, reason: 'cookie 里没有 MUSIC_U');

    final raw = await client.playmodeIntelligenceRaw(
      songId: _songId,
      playlistId: _playlistId,
      count: 3,
    );
    // ignore: avoid_print
    print('[capture] code=${NeteaseClient.bodyCode(raw)} len=${raw.length}');

    final dir = Directory('test/fixtures');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    // 只保留前 3 条：songInfo 原样，避免 520KB 大文件入库。
    // （裁剪放在 Dart 里做：PowerShell 5.1 的 ConvertFrom-Json 在这个深度会报错。）
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final data = decoded['data'];
    final trimmed = {
      'code': decoded['code'],
      'message': decoded['message'],
      'data': data is List ? data.take(3).toList() : const [],
    };
    File('test/fixtures/netease_intelligence.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(trimmed),
    );
    if (data is List && data.isNotEmpty) {
      final first = data.first as Map<String, dynamic>;
      final info = first['songInfo'];
      // ignore: avoid_print
      print('[capture] dataLen=${data.length} itemKeys=${first.keys.join(',')}');
      if (info is Map) {
        // ignore: avoid_print
        print('[capture] songInfoKeys=${info.keys.join(',')}');
      } else {
        // ignore: avoid_print
        print('[capture] songInfo is ${info.runtimeType}');
      }
    } else {
      // ignore: avoid_print
      print('[capture] data 为空：$raw');
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}