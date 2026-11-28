/// 听歌统计聚合（移植自 EchoMusic `historyStats.ts`，口径统一）：
///
/// - 每首歌只按「最后播放」的日期/时刻计入足迹，绝不伪造事件时间线
///   （存储层语义：一条历史 = 一首歌，[HistoryEntry.playedAt] 即最后播放）。
/// - 「已记录时长」优先取终身聚合（独立于历史裁剪/删除，见 `ListenTotals`）；
///   缺省时回退为逐条累加条目内的实听毫秒（兼容旧数据口径）。
/// - 排序与 EchoMusicNext 一致：歌手按 plays→songs→名称（码点序），
///   歌曲按 plays→最后播放时间。
/// - 与 EchoMusic 的差异：Track 只有歌手字符串（无结构化列表），歌手拆名走
///   分隔符路径；空名与「未知歌手」不进歌手榜也不计入歌手数（对齐本页旧口径）。
/// - 只产出数值与比例；展示文案由 UI 层本地化。
library;

import 'package:overtone/data/storage/overtone_db.dart';

/// 常听歌手榜条目。
class HistoryTopArtist {
  const HistoryTopArtist({
    required this.name,
    required this.songs,
    required this.plays,
    required this.ratio,
  });

  final String name;

  /// 该歌手的曲目数（去重后）。
  final int songs;

  /// 加权播放次数（Σ playCount）。
  final int plays;

  /// plays / 榜首 plays；排行条宽度用。
  final double ratio;
}

/// 最常播放歌曲条目。
class HistoryTopSong {
  const HistoryTopSong({required this.entry, required this.plays});

  final HistoryEntry entry;

  /// 加权播放次数。
  final int plays;

  /// 最后播放时间戳（ms）。
  int get lastPlayedAt => entry.playedAt;
}

/// 足迹日历窗口天数（对齐 EchoMusic/Next：以本周日为窗尾回溯 35 天）。
const int kCalendarDays = 35;

/// 足迹日历中的一天。
class HistoryCalendarDay {
  const HistoryCalendarDay({
    required this.date,
    required this.day,
    required this.count,
    required this.ratio,
    required this.isToday,
    required this.isFuture,
  });

  /// 当天 0 点。
  final DateTime date;

  /// 日号（月内第几天）。
  final int day;

  /// 最后播放落在这一天的歌曲数。
  final int count;

  /// count / 窗口内最大值；热力着色用。
  final double ratio;

  final bool isToday;

  /// 窗尾（本周日）尚未到来的日子：置灰显示。
  final bool isFuture;
}

/// 最常听专辑。
class HistoryTopAlbum {
  const HistoryTopAlbum({
    required this.name,
    required this.cover,
    required this.plays,
    required this.songs,
  });

  final String name;

  /// 专辑内播放次数最高那首的封面（对齐 EchoMusic coverPlays 口径）。
  final String cover;

  /// 加权播放次数（Σ playCount）。
  final int plays;

  /// 专辑内歌曲数（去重条目数）。
  final int songs;
}

/// 一组历史条目的统计快照。
class HistoryStatsSnapshot {
  const HistoryStatsSnapshot({
    required this.totalSongs,
    required this.totalPlays,
    required this.listenedMs,
    required this.artistCount,
    required this.replayed,
    required this.replayPercent,
    required this.topArtists,
    required this.topSongs,
    required this.topAlbum,
    required this.calendarDays,
    required this.calendarSongs,
    required this.calendarStart,
    required this.hourCounts24,
    required this.peakHour,
  });

  /// 听过的歌曲（去重条目数）。
  final int totalSongs;

  /// 总播放次数（Σ playCount）。
  final int totalPlays;

  /// 已记录时长（终身聚合优先；ms）。
  final int listenedMs;

  /// 常听歌手数（去重、排除未知）。
  final int artistCount;

  /// 播过不止一次的歌曲数。
  final int replayed;

  /// 复听歌曲占比（百分比整数，四舍五入）。
  final int replayPercent;

  /// 常听歌手 TOP 榜（最多 12 位）。
  final List<HistoryTopArtist> topArtists;

  /// 最常播放歌曲（最多 6 首）。
  final List<HistoryTopSong> topSongs;

  /// 最常听专辑；无专辑数据 = null。
  final HistoryTopAlbum? topAlbum;

  /// [kCalendarDays] 天足迹日历（窗口首日为周一）。
  final List<HistoryCalendarDay> calendarDays;

  /// 窗口内足迹总数（Σ count）。
  final int calendarSongs;

  /// 窗口首日 0 点；与今天拼「MM.dd — MM.dd」范围标签。
  final DateTime calendarStart;

  /// 24 小时分布（按最后播放时刻；每小时的歌曲数）。
  final List<int> hourCounts24;

  /// 最常听的整点小时；无数据 = -1。
  final int peakHour;
}

/// 歌手名拆分：按分隔符（`,` `，` `、` `/` `&` `feat.` `ft.`）切原始串并去重。
/// 对应 EchoMusic `artistNames` 的字符串拆分路径。
List<String> splitArtistNames(String raw) {
  final separators = RegExp(
    r'\s*(?:,|，|、|/|&| feat\.?| ft\.?)\s*',
    caseSensitive: false,
  );
  final names = <String>[];
  final seen = <String>{};
  for (final part in raw.split(separators)) {
    final name = part.trim();
    if (name.isEmpty) continue;
    if (seen.add(name)) names.add(name);
  }
  return names;
}

class _ArtistAgg {
  _ArtistAgg(this.name);

  final String name;
  int plays = 0;
  int songs = 0;
}

class _AlbumAgg {
  _AlbumAgg(this.name);

  final String name;
  int plays = 0;
  int songs = 0;
  String cover = '';
  int coverPlays = -1;
}

/// 从播放历史条目聚合出统计快照。`listenedTotalMs` 为终身聚合的实听毫秒
/// （[OvertoneDb.readListenTotalMs]）；null 时回退为条目求和。
HistoryStatsSnapshot buildHistoryStats(
  List<HistoryEntry> entries, {
  int? listenedTotalMs,
  DateTime? now,
}) {
  final nowDate = now ?? DateTime.now();
  final today = DateTime(nowDate.year, nowDate.month, nowDate.day);

  var totalPlays = 0;
  var replayed = 0;
  var entriesListenedMs = 0;

  final artists = <String, _ArtistAgg>{};
  final albums = <String, _AlbumAgg>{};
  final songs = <HistoryTopSong>[];
  final dateCounts = <int, int>{};
  final hourCounts = List<int>.filled(24, 0);

  for (final e in entries) {
    // EchoMusic 口径：playCount 缺省/非法按 1。
    final plays = e.playCount > 1 ? e.playCount : 1;
    totalPlays += plays;
    if (e.playCount > 1) replayed++;
    if (e.listenedMs > 0) entriesListenedMs += e.listenedMs;

    for (final name in splitArtistNames(e.track.artist)) {
      if (name == '未知歌手') continue; // 空名已被 splitArtistNames 过滤
      final agg = artists.putIfAbsent(name, () => _ArtistAgg(name));
      agg.plays += plays;
      agg.songs += 1;
    }

    // 专辑聚合：空名不进榜（对齐歌手口径）。封面按「播放次数最高」选取
    // （EchoMusic coverPlays：plays 更高才换封面）。
    final albumName = e.track.album.trim();
    if (albumName.isNotEmpty) {
      final agg = albums.putIfAbsent(albumName, () => _AlbumAgg(albumName));
      agg.plays += plays;
      agg.songs += 1;
      final cover = e.track.coverUrl;
      if (cover.isNotEmpty && plays > agg.coverPlays) {
        agg.cover = cover;
        agg.coverPlays = plays;
      }
    }

    songs.add(HistoryTopSong(entry: e, plays: plays));

    final dt = DateTime.fromMillisecondsSinceEpoch(e.playedAt);
    final entryStart =
        DateTime(dt.year, dt.month, dt.day).millisecondsSinceEpoch;
    dateCounts[entryStart] = (dateCounts[entryStart] ?? 0) + 1;
    hourCounts[dt.hour]++;
  }

  final totalSongs = entries.length;
  // 终身累计优先；缺省/非法值回退条目求和（对齐 EchoMusic listenedMs 口径）。
  final listenedMs = listenedTotalMs ?? entriesListenedMs;

  final artistList = artists.values.toList()
    ..sort((a, b) {
      final byPlays = b.plays.compareTo(a.plays);
      if (byPlays != 0) return byPlays;
      final bySongs = b.songs.compareTo(a.songs);
      if (bySongs != 0) return bySongs;
      return a.name.compareTo(b.name); // UTF-16 码点序，对齐 Next
    });
  final maxArtistPlays = artistList.isEmpty ? 1 : artistList.first.plays;
  final topArtists = [
    for (final a in artistList.take(12))
      HistoryTopArtist(
        name: a.name,
        songs: a.songs,
        plays: a.plays,
        ratio: a.plays / maxArtistPlays,
      ),
  ];

  songs.sort((a, b) {
    final byPlays = b.plays.compareTo(a.plays);
    if (byPlays != 0) return byPlays;
    return b.lastPlayedAt.compareTo(a.lastPlayedAt);
  });
  final topSongs = songs.take(6).toList();

  // 35 天日历窗口：窗尾 = 本周日（Dart weekday 周一=1…周日=7，恰为 Qt/Next
  // 的 ISO 语义），窗首回溯 34 天 → 一定是周一。跨日按 24h 步进（与
  // EchoMusic 同口径；无夏令时地区的边界与真实日历一致）。
  const dayMs = 24 * 60 * 60 * 1000;
  final todayStartMs = today.millisecondsSinceEpoch;
  final calendarEndMs = todayStartMs + (7 - nowDate.weekday) * dayMs;
  final calendarStartMs = calendarEndMs - (kCalendarDays - 1) * dayMs;
  var calendarMax = 1;
  for (var i = 0; i < kCalendarDays; i++) {
    final c = dateCounts[calendarStartMs + i * dayMs] ?? 0;
    if (c > calendarMax) calendarMax = c;
  }
  final calendarDays = <HistoryCalendarDay>[];
  var calendarSongs = 0;
  for (var i = 0; i < kCalendarDays; i++) {
    final startMs = calendarStartMs + i * dayMs;
    final date = DateTime.fromMillisecondsSinceEpoch(startMs);
    final count = dateCounts[startMs] ?? 0;
    calendarSongs += count;
    calendarDays.add(
      HistoryCalendarDay(
        date: date,
        day: date.day,
        count: count,
        ratio: count / calendarMax,
        isToday: startMs == todayStartMs,
        isFuture: startMs > todayStartMs,
      ),
    );
  }

  // 最常听专辑：plays → songs → 名称码点序取榜首。
  HistoryTopAlbum? topAlbum;
  if (albums.isNotEmpty) {
    final albumList = albums.values.toList()
      ..sort((a, b) {
        final byPlays = b.plays.compareTo(a.plays);
        if (byPlays != 0) return byPlays;
        final bySongs = b.songs.compareTo(a.songs);
        if (bySongs != 0) return bySongs;
        return a.name.compareTo(b.name);
      });
    topAlbum = HistoryTopAlbum(
      name: albumList.first.name,
      cover: albumList.first.cover,
      plays: albumList.first.plays,
      songs: albumList.first.songs,
    );
  }

  var peakHour = -1;
  for (var h = 0; h < 24; h++) {
    if (hourCounts[h] > (peakHour < 0 ? 0 : hourCounts[peakHour])) peakHour = h;
  }

  final replayPercent =
      totalSongs > 0 ? (replayed * 100 / totalSongs).round() : 0;

  return HistoryStatsSnapshot(
    totalSongs: totalSongs,
    totalPlays: totalPlays,
    listenedMs: listenedMs,
    artistCount: artists.length,
    replayed: replayed,
    replayPercent: replayPercent,
    topArtists: topArtists,
    topSongs: topSongs,
    topAlbum: topAlbum,
    calendarDays: calendarDays,
    calendarSongs: calendarSongs,
    calendarStart: DateTime.fromMillisecondsSinceEpoch(calendarStartMs),
    hourCounts24: hourCounts,
    peakHour: peakHour,
  );
}
