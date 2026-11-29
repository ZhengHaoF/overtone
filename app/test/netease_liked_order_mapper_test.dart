import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/core/api/netease/netease_mappers.dart';
import 'package:overtone/core/source/music_source.dart';

/// 「我喜欢的音乐」排序回归：必须用歌单自身的 `trackIds` 顺序。
///
/// 线上实测（2026-11-29）：`song/like/get` 前 5 是 `65536,167942,…`，
/// 歌单 `trackIds` 前 5 是 `401723020,1376873330,…` —— 两者顺序不同。
/// 页面「默认排序」直接沿用数据源顺序，所以取数必须走 trackIds。
void main() {
  test('mapNeteasePlaylistTrackIds 保序（不排序、不按 id 大小）', () {
    const raw =
        '{"code":200,"playlist":{"trackIds":[{"id":30},{"id":10},{"id":20}]}}';
    expect(mapNeteasePlaylistTrackIds(raw), [30, 10, 20]);
  });

  test('缺 playlist / trackIds 结构异常 → 空列表（不抛）', () {
    expect(mapNeteasePlaylistTrackIds('{"code":200}'), isEmpty);
    expect(mapNeteasePlaylistTrackIds('{"code":200,"playlist":{}}'), isEmpty);
    expect(
      mapNeteasePlaylistTrackIds('{"code":200,"playlist":{"trackIds":"x"}}'),
      isEmpty,
    );
    // 非法 id 跳过，其余保序
    expect(
      mapNeteasePlaylistTrackIds(
        '{"code":200,"playlist":{"trackIds":[{"id":5},{"id":0},{"id":-1},{"id":7}]}}',
      ),
      [5, 7],
    );
  });

  test('code 非 200 → 抛 SourceFailure（不静默返回空）', () {
    expect(
      () => mapNeteasePlaylistTrackIds('{"code":404,"message":"歌单不存在"}'),
      throwsA(isA<SourceFailure>()),
    );
  });
}