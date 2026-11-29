import '../models/track.dart';

/// 按歌单内全局位序**升序**排列（对齐 EchoMusic
/// `orderByPlaylistPosition(items, song => song.playlistSort)`）。
///
/// 实测口径（2026-11-30，酷狗 `/v4/get_list_all_file_v3`）：
/// - 服务端按 `sort` 升序分页（页首 328 / 628 / 928），但**页内顺序并不保证**
///   → 直接拼接会得到「看起来乱」的列表；
/// - 因此必须把各页拼完后按 `sort` 统一升序重排一次（`sort` 0 就是第一位）；
/// - `sort` 缺失（本仓用 `-1` 表示）沉底；同值保持原有相对顺序（稳定）。
List<Track> orderByPlaylistSort(List<Track> items) {
  if (items.length < 2) return List<Track>.of(items);
  // 全都没拿到位序：保持服务端原序（不做无意义重排）。
  if (!items.any((t) => t.playlistSort >= 0)) return List<Track>.of(items);
  final indexed = [
    for (var i = 0; i < items.length; i++) (index: i, track: items[i]),
  ];
  indexed.sort((a, b) {
    final va = a.track.playlistSort >= 0 ? a.track.playlistSort : null;
    final vb = b.track.playlistSort >= 0 ? b.track.playlistSort : null;
    if (va == null && vb == null) return a.index - b.index;
    if (va == null) return 1; // 缺失沉底
    if (vb == null) return -1;
    if (va == vb) return a.index - b.index; // 稳定
    return va - vb; // 升序
  });
  return [for (final e in indexed) e.track];
}