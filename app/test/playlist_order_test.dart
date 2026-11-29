import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/core/models/track.dart';
import 'package:overtone/core/source/music_platform.dart';
import 'package:overtone/core/utils/playlist_order.dart';

/// 酷狗「我喜欢」排序：对齐 EchoMusic
/// `orderByCollectTime(items, song => song.playlistSort)`。
///
/// 上游 `/v4/get_list_all_file_v3` 每条记录带 `sort`（歌单自定义顺序），
/// 值越大越靠前；0/缺失沉底；同值稳定。
Track _t(String id, int sort) => Track(
  id: id,
  name: 'song-$id',
  artist: 'artist',
  album: 'album',
  coverUrl: '',
  durationMs: 1000,
  platform: MusicPlatform.kugou,
  playlistSort: sort,
);

void main() {
  test('按 sort 倒序：值大的在前', () {
    final out = orderByPlaylistSort([
      _t('a', 10),
      _t('b', 30),
      _t('c', 20),
    ]);
    expect(out.map((t) => t.id), ['b', 'c', 'a']);
  });

  test('sort=0 / 缺失沉底，且保持原有相对顺序', () {
    final out = orderByPlaylistSort([
      _t('z1', 0),
      _t('a', 50),
      _t('z2', 0),
      _t('b', 5),
    ]);
    expect(out.map((t) => t.id), ['a', 'b', 'z1', 'z2']);
  });

  test('同值稳定：不改变原有顺序', () {
    final out = orderByPlaylistSort([
      _t('a', 7),
      _t('b', 7),
      _t('c', 7),
    ]);
    expect(out.map((t) => t.id), ['a', 'b', 'c']);
  });

  test('负数按未设置处理（沉底）', () {
    final out = orderByPlaylistSort([
      _t('neg', -3),
      _t('pos', 2),
    ]);
    expect(out.map((t) => t.id), ['pos', 'neg']);
  });

  test('空列表 / 单元素不崩', () {
    expect(orderByPlaylistSort(const []), isEmpty);
    expect(orderByPlaylistSort([_t('a', 1)]).single.id, 'a');
  });

  test('跨页拼接后再排（模拟多页合并）', () {
    // 第 1 页 sort 较小、第 2 页较大 —— 必须全局重排而不是逐页排。
    final page1 = [_t('p1a', 100), _t('p1b', 90)];
    final page2 = [_t('p2a', 300), _t('p2b', 250)];
    final out = orderByPlaylistSort([...page1, ...page2]);
    expect(out.map((t) => t.id), ['p2a', 'p2b', 'p1a', 'p1b']);
  });
}