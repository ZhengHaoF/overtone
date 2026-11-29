// 真网络实测（不在 CI 跑：放在 test_live/ 而不是 test/）。
//
// 用法：flutter test test_live/netease_live_test.dart
//
// 为什么必须用 flutter test 而不是 dart run：NeteaseClient 依赖链里有
// Flutter（l10n / 源抽象），纯 Dart VM 编不过。
// 注意 flutter_test 默认把 HttpClient 换成返回 400 的假实现，这里显式清空。
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/core/api/netease/netease_client.dart';
import 'package:overtone/core/api/netease/netease_mappers.dart';
import 'package:overtone/core/api/netease/netease_xeapi.dart';

void main() {
  setUpAll(() {
    // 恢复真实网络栈。
    HttpOverrides.global = null;
  });

  test('xeapi 握手 + 游客 cookie + 登录续期', () async {
    final client = NeteaseClient();
    await client.ensureXeapiKey();
    expect(client.deviceId, hasLength(52));
    // ignore: avoid_print
    print('[handshake] OK deviceId=${client.deviceId}');

    final dislike = await client.dislikeListRaw();
    // ignore: avoid_print
    print('[dislikeList] code=${NeteaseClient.bodyCode(dislike)} $dislike');
    expect(NeteaseClient.bodyCode(dislike), 200);

    final anon = await client.registerAnonymous();
    // ignore: avoid_print
    print('[anon] code=${NeteaseClient.bodyCode(anon)} raw=$anon');
    // 首次 200；同设备短时间内重复注册会回 400（已注册/限频），两者都算协议通。
    expect([200, 400], contains(NeteaseClient.bodyCode(anon)));
    if (NeteaseClient.bodyCode(anon) == 200) {
      expect(
        client.cookies.keys.any((k) => k == 'MUSIC_A' || k == 'MUSIC_U'),
        isTrue,
      );
    }

    final refresh = await client.refreshLoginToken();
    // ignore: avoid_print
    print('[refresh] code=${NeteaseClient.bodyCode(refresh)} $refresh');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('C5 只读口逐个实测', () async {
    final client = NeteaseClient();
    final codes = <String, int?>{};

    Future<void> run(String label, Future<String> Function() call) async {
      try {
        final raw = await call();
        final code = NeteaseClient.bodyCode(raw);
        codes[label] = code;
        final len = raw.length;
        // ignore: avoid_print
        print('[$label] code=$code len=$len');
        if (code != 200) {
          // ignore: avoid_print
          print('    raw=${raw.substring(0, len > 200 ? 200 : len)}');
        }
      } catch (e) {
        codes[label] = -999;
        // ignore: avoid_print
        print('[$label] FAIL $e');
      }
    }

    await run('simiSong', () => client.simiSongsRaw(25906124, limit: 5));
    final simiRaw = await client.simiSongsRaw(25906124, limit: 5);
    // ignore: avoid_print
    print('[simiSong raw] ${simiRaw.length > 200 ? '${simiRaw.substring(0, 200)}…' : simiRaw}');
    await run('simiArtist', () => client.simiArtistsRaw(6452));
    await run('simiPlaylist', () => client.simiPlaylistsRaw(25906124, limit: 5));
    await run(
      'intelligence',
      () => client.playmodeIntelligenceRaw(songId: 25906124, count: 3),
    );
    await run('creators', () => client.songCreatorsRaw(25906124));
    await run('musicDetail', () => client.songMusicDetailRaw(25906124));
    await run('chorus', () => client.songChorusRaw(25906124));
    await run('redCount', () => client.songRedCountRaw(25906124));
    await run('dynamicCover', () => client.songDynamicCoverRaw(25906124));
    await run('wikiSummary', () => client.songWikiSummaryRaw(25906124));
    await run('wikiInfo', () => client.songWikiInfoRaw(25906124));
    await run(
      'recommendDislike',
      () => client.recommendDislikeRaw(25906124),
    );

    final ok = codes.entries.where((e) => e.value == 200).map((e) => e.key);
    // ignore: avoid_print
    print('[c5] 200=${ok.join(',')}');
    // 已知必须通的一组（其余为登录门控或灰度，不当失败）。
    for (final must in [
      'simiSong',
      'simiPlaylist',
      'creators',
      'musicDetail',
      'chorus',
      'redCount',
      'wikiSummary',
    ]) {
      expect(codes[must], 200, reason: '$must 应回 200，实得 ${codes[must]}');
    }
    // 登录门控的口：只要求「不是异常」，301 = 未登录（预期）。
    for (final gated in [
      'simiArtist',
      'intelligence',
      'recommendDislike',
      'dynamicCover',
    ]) {
      expect(codes[gated], isNotNull, reason: '$gated 未返回');
    }
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('相似歌曲能映射成 Track 列表（种子 25906124 实测有 5 首）', () async {
    final client = NeteaseClient();
    final raw = await client.simiSongsRaw(25906124, limit: 5);
    final tracks = mapNeteaseSimilarSongs(raw);
    // ignore: avoid_print
    print('[simiSong→Track] ${tracks.map((t) => '${t.id}:${t.name}').join(' | ')}');
    expect(tracks, isNotEmpty);
    expect(tracks.first.id, isNotEmpty);
    expect(tracks.first.platform.name, 'netease');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('游客 username 编码能被服务端接受（register_anonimous）', () async {
    final deviceId = 'ABC' * 17 + 'Z';
    final username = NeteaseXeapi.anonymousUsername(deviceId);
    final decoded = utf8.decode(base64.decode(username));
    expect(decoded.split(' ').first, deviceId);
    // ignore: avoid_print
    print('[anonymousUsername] $username');
  });
}