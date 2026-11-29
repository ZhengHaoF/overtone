import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/core/models/track.dart';
import 'package:overtone/core/source/music_platform.dart';
import 'package:overtone/core/utils/playlist_order.dart';

/// 酷狗「我喜欢」排序：对齐 EchoMusic
/// `orderByPlaylistPosition(items, song => song.playlistSort)`。
///
/// 依据 2026-11-30 实测：`/v4/get_list_all_file_v3` 按 `sort` 升序分页，
/// 但**页内顺序不保证**，所以必须跨页拼完再统一升序重排。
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
  test('按 sort 升序：值小的在前，0 就是第一位', () {
    final out = orderByPlaylistSort([
      _t('a', 328),
      _t('b', 928),
      _t('c', 0),
      _t('d', 628),
    ]);
    expect(out.map((t) => t.id), ['c', 'a', 'd', 'b']);
  });

  test('缺失（-1）沉底，保持原有相对顺序', () {
    final out = orderByPlaylistSort([
      _t('m1', -1),
      _t('a', 5),
      _t('m2', -1),
      _t('b', 1),
    ]);
    expect(out.map((t) => t.id), ['b', 'a', 'm1', 'm2']);
  });

  test('同值稳定：不改变原有顺序', () {
    final out = orderByPlaylistSort([
      _t('a', 7),
      _t('b', 7),
      _t('c', 7),
    ]);
    expect(out.map((t) => t.id), ['a', 'b', 'c']);
  });

  test('全都没位序（-1）时保持服务端原序', () {
    final out = orderByPlaylistSort([
      _t('x', -1),
      _t('y', -1),
      _t('z', -1),
    ]);
    expect(out.map((t) => t.id), ['x', 'y', 'z']);
  });

  test('空列表 / 单元素不崩', () {
    expect(orderByPlaylistSort(const []), isEmpty);
    expect(orderByPlaylistSort([_t('a', 1)]).single.id, 'a');
  });

  test('跨页拼接后全局升序（页内乱序、页首递增的实测形态）', () {
    // 实测：page1 页首 sort=328，page2 页首 628，page3 页首 928；
    // 页内顺序不保证，所以刻意打乱。
    final page1 = [_t('p1b', 330), _t('p1a', 328)];
    final page2 = [_t('p2b', 630), _t('p2a', 628)];
    final page3 = [_t('p3a', 928)];
    final out = orderByPlaylistSort([...page1, ...page2, ...page3]);
    expect(out.map((t) => t.id), ['p1a', 'p1b', 'p2a', 'p2b', 'p3a']);
  });
}