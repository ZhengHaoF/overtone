import '../models/track.dart';

/// 按歌单自定义顺序全局倒序（对齐 EchoMusic
/// `orderByCollectTime(items, song => song.playlistSort)`）。
///
/// 酷狗把歌单顺序存在每条记录的 `sort` 字段上：
/// - 值越大越靠前（新加入的在前，即「加入时间倒序」）；
/// - `sort` 为 0 / 缺失的条目沉底；
/// - 同值保持原有相对顺序（稳定排序）。
///
/// 为什么要在这里排：`/v4/get_list_all_file_v3` 是**分页**返回的，服务端顺序
/// 并不保证就是歌单顺序；EchoMusic 也是把各页拼起来后统一按该字段排一次。
List<Track> orderByPlaylistSort(List<Track> items) {
  if (items.length < 2) return List<Track>.of(items);
  final indexed = [
    for (var i = 0; i < items.length; i++) (index: i, track: items[i]),
  ];
  indexed.sort((a, b) {
    final va = a.track.playlistSort > 0 ? a.track.playlistSort : 0;
    final vb = b.track.playlistSort > 0 ? b.track.playlistSort : 0;
    if (va == vb) return a.index - b.index; // 稳定：同值保原序
    if (va == 0) return 1; // 0 沉底
    if (vb == 0) return -1;
    return vb - va; // 倒序：大的在前
  });
  return [for (final e in indexed) e.track];
}