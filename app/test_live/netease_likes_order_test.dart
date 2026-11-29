// 真网络核对：「我喜欢的音乐」的顺序是否 == 歌单 trackIds 顺序。
//
// 用法：NETEASE_COOKIE="MUSIC_U=..." flutter test test_live/netease_likes_order_test.dart
@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/core/api/netease/netease_client.dart';
import 'package:overtone/core/api/netease/netease_mappers.dart';
import 'package:overtone/data/sources/netease/netease_source.dart';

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

  test('likedTracks 顺序 == 我喜欢的音乐 trackIds 顺序', () async {
    final client = NeteaseClient();
    final seeded = Platform.environment['NETEASE_COOKIE'] ?? '';
    expect(seeded, isNotEmpty, reason: '需要 NETEASE_COOKIE');
    client.seedCookies(_parseCookie(seeded));
    expect(client.hasLogin, isTrue);

    final account = await client.accountRaw();
    final uid =
        int.tryParse(
          RegExp(r'"userId"\s*:\s*(\d+)').firstMatch(account)?.group(1) ?? '',
        ) ??
        0;
    expect(uid, greaterThan(0));

    // 歌单侧：trackIds 顺序（网页端展示顺序）
    final page = mapNeteaseUserPlaylists(
      await client.userPlaylistsRaw(uid, limit: 1000),
    );
    final liked = page.created.where((p) => p.isDefault).toList();
    expect(liked, isNotEmpty, reason: '未找到 specialType==5 的默认单');
    final playlistId = int.parse(liked.first.id);
    final trackIds = mapNeteasePlaylistTrackIds(
      await client.playlistDetailRaw(playlistId, n: 100000),
    );
    // ignore: avoid_print
    print('[likes] 歌单id=$playlistId trackIds=${trackIds.length} '
        '前5=${trackIds.take(5).join(',')}');

    // 旧路径：song/like/get 的 id 顺序
    final likeIds = mapNeteaseLikedSongIds(await client.likedSongIdsRaw(uid));
    // ignore: avoid_print
    print('[likes] song/like/get 前5=${likeIds.take(5).join(',')} '
        '顺序是否相同=${_samePrefix(trackIds, likeIds, 5)}');

    // 源层：likedTracks()（新实现）
    final source = NeteaseSource(client: client);
    final result = await source.likedTracks();
    final tracks = result.tracks;
    // ignore: avoid_print
    print('[likes] likedTracks=${tracks.length} '
        'unavailable=${result.unavailable.length} '
        '合计=${result.length} / 歌单=${trackIds.length}');
    if (result.unavailable.isNotEmpty) {
      // ignore: avoid_print
      print('[likes] 灰行前5：'
          '${result.unavailable.take(5).map((e) => '${e.id}(${e.reason})').join(' | ')}');
    }
    // ignore: avoid_print
    print('[likes] 前8首：'
        '${tracks.take(8).map((t) => '${t.id}:${t.name}').join(' | ')}');

    expect(tracks, isNotEmpty);
    // 灰行不静默丢弃：可用 + 不可用 == 歌单总数
    expect(result.length, trackIds.length, reason: '可用 + 灰行 应等于歌单曲目数');
    // 核心不变量：前 10 个 id 与歌单 trackIds 顺序一致
    final expected = trackIds.take(10).map((e) => '$e').toList();
    final actual = tracks.take(10).map((t) => t.id).toList();
    expect(actual, expected, reason: 'likedTracks 未按歌单 trackIds 顺序');
  }, timeout: const Timeout(Duration(minutes: 3)));
}

bool _samePrefix(List<int> a, List<int> b, int n) {
  final len = a.length < b.length ? a.length : b.length;
  final m = n < len ? n : len;
  for (var i = 0; i < m; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}