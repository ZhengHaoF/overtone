import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/core/models/track.dart';
import 'package:overtone/data/storage/overtone_db.dart';
import 'package:overtone/features/history/history_stats.dart';

/// EchoMusic `historyStats.ts` 口径的 Dart 移植测试。
void main() {
  Track t(
    String id, {
    String artist = 'artist',
    String album = 'album',
    String coverUrl = '',
    int durationMs = 1000,
  }) =>
      Track(
        id: id,
        name: 'song $id',
        artist: artist,
        album: album,
        coverUrl: coverUrl,
        durationMs: durationMs,
      );

  HistoryEntry entry(
    Track track, {
    required int playedAt,
    int playCount = 1,
    int listenedMs = 0,
  }) => HistoryEntry(
    track: track,
    playedAt: playedAt,
    playCount: playCount,
    listenedMs: listenedMs,
  );

  // 2026-11-27 12:00 当作「现在」。
  final now = DateTime(2026, 11, 27, 12);
  int at(DateTime dt) => dt.millisecondsSinceEpoch;

  test('totals: songs / plays / replay percent', () {
    final stats = buildHistoryStats([
      entry(t('a'), playedAt: at(now), playCount: 3),
      entry(t('b'), playedAt: at(now)),
      entry(t('c'), playedAt: at(now), playCount: 0), // 老数据非法值按 1
    ], now: now);

    expect(stats.totalSongs, 3);
    expect(stats.totalPlays, 5); // 3 + 1 + max(1, 0)
    expect(stats.replayed, 1);
    expect(stats.replayPercent, 33); // 1/3 四舍五入
  });

  test('listenedMs prefers lifetime total, falls back to entries', () {
    final entries = [
      entry(t('a'), playedAt: at(now), listenedMs: 1500),
      entry(t('b'), playedAt: at(now), listenedMs: 2500),
    ];
    final withTotal = buildHistoryStats(
      entries,
      listenedTotalMs: 90000,
      now: now,
    );
    expect(withTotal.listenedMs, 90000);

    final fallback = buildHistoryStats(entries, now: now);
    expect(fallback.listenedMs, 4000);
  });

  group('artist aggregation', () {
    test('splits multi-artist strings and dedupes names', () {
      final stats = buildHistoryStats([
        entry(
          t('a', artist: '周杰伦 / 方文山'),
          playedAt: at(now),
          playCount: 2,
        ),
        entry(t('b', artist: '周杰伦 feat. 方文山'), playedAt: at(now)),
      ], now: now);

      expect(stats.artistCount, 2); // 周杰伦、方文山（跨曲去重）
      final names = stats.topArtists.map((a) => a.name).toList();
      expect(names, containsAll(['周杰伦', '方文山']));
      final jay = stats.topArtists.singleWhere((a) => a.name == '周杰伦');
      expect(jay.plays, 3); // 2 + 1
      expect(jay.songs, 2);
    });

    test('empty and unknown artists stay out of the ranking', () {
      final stats = buildHistoryStats([
        entry(t('a', artist: ''), playedAt: at(now)),
        entry(t('b', artist: '未知歌手'), playedAt: at(now)),
      ], now: now);

      expect(stats.artistCount, 0);
      expect(stats.topArtists, isEmpty);
    });

    test('sorting: plays → songs → name; ratio anchored to the top', () {
      final stats = buildHistoryStats([
        entry(t('a', artist: '甲'), playedAt: at(now), playCount: 4),
        entry(t('b', artist: '乙'), playedAt: at(now), playCount: 2),
        entry(t('c', artist: '丙'), playedAt: at(now), playCount: 2),
      ], now: now);

      expect(stats.topArtists.first.name, '甲');
      expect(stats.topArtists.first.plays, 4);
      expect(stats.topArtists.first.ratio, 1.0);
      // 乙/丙同 plays 同 songs：码点序（丙 U+4E19 < 乙 U+4E59）。
      expect(
        stats.topArtists.sublist(1).map((a) => a.name).toList(),
        ['丙', '乙'],
      );
      expect(stats.topArtists.last.ratio, closeTo(0.5, 0.001));
    });
  });

  test('top songs: plays desc, then last played desc; capped at 6', () {
    final entries = [
      entry(t('old'), playedAt: at(now.subtract(const Duration(days: 2))), playCount: 5),
      entry(t('hot'), playedAt: at(now), playCount: 5),
      entry(t('mid'), playedAt: at(now), playCount: 1),
      for (var i = 0; i < 5; i++)
        entry(t('fill$i'), playedAt: at(now), playCount: 1),
    ];
    final stats = buildHistoryStats(entries, now: now);

    expect(stats.topSongs, hasLength(6));
    // hot 与 old 同 plays（5），按最后播放时间取新者。
    expect(stats.topSongs.first.entry.track.id, 'hot');
    expect(stats.topSongs[1].entry.track.id, 'old');
  });

  test("calendar window spans 35 days ending on this week's Sunday", () {
    // 2026-11-27 是周五 → 窗尾 = 11-29（周日），窗首 = 10-26（周一）。
    final stats = buildHistoryStats([
      entry(t('today'), playedAt: at(DateTime(2026, 11, 27, 9))),
      entry(t('yesterday'), playedAt: at(DateTime(2026, 11, 26, 22))),
      entry(t('edge'), playedAt: at(DateTime(2026, 10, 26, 8))),
      entry(t('tooOld'), playedAt: at(DateTime(2026, 10, 18, 8))),
    ], now: now);

    expect(stats.calendarDays, hasLength(35));
    expect(stats.calendarStart, DateTime(2026, 10, 26));
    expect(stats.calendarDays.first.date, DateTime(2026, 10, 26));
    expect(stats.calendarDays.last.date, DateTime(2026, 11, 29));
    // 今天恰一格，之后的两天（11-28/29）置灰。
    final todayCells = stats.calendarDays.where((d) => d.isToday).toList();
    expect(todayCells, hasLength(1));
    expect(todayCells.single.count, 1);
    expect(stats.calendarDays.where((d) => d.isFuture), hasLength(2));
    // 10-18 在窗外不进足迹；10-26 窗首边界计入。
    expect(stats.calendarSongs, 3);
  });

  test('calendar ratio anchors to the window max', () {
    final stats = buildHistoryStats([
      entry(t('a'), playedAt: at(DateTime(2026, 11, 27, 10))),
      entry(t('b'), playedAt: at(DateTime(2026, 11, 27, 11))),
      entry(t('c'), playedAt: at(DateTime(2026, 11, 25, 20))),
    ], now: now);

    final todayCell = stats.calendarDays.firstWhere((d) => d.isToday);
    expect(todayCell.count, 2);
    expect(todayCell.ratio, 1.0);
    final solo = stats.calendarDays.firstWhere((d) => d.count == 1);
    expect(solo.ratio, closeTo(0.5, 0.001));
  });

  group('top album', () {
    test('aggregates plays/songs and picks the hottest cover', () {
      final stats = buildHistoryStats([
        entry(
          t('a', album: '专辑X', coverUrl: 'x1'),
          playedAt: at(now),
          playCount: 3,
        ),
        entry(
          t('b', album: '专辑X', coverUrl: 'x2'),
          playedAt: at(now),
        ),
        entry(
          t('c', album: '专辑Y', coverUrl: 'y1'),
          playedAt: at(now),
          playCount: 2,
        ),
      ], now: now);

      expect(stats.topAlbum, isNotNull);
      expect(stats.topAlbum!.name, '专辑X');
      expect(stats.topAlbum!.plays, 4); // 3 + 1
      expect(stats.topAlbum!.songs, 2);
      // 封面取专辑内播放次数最高的那首。
      expect(stats.topAlbum!.cover, 'x1');
    });

    test('empty album names stay out of the ranking', () {
      final stats = buildHistoryStats([
        entry(t('a', album: ''), playedAt: at(now)),
      ], now: now);
      expect(stats.topAlbum, isNull);
    });
  });

  test('hourly footprint and peak hour', () {
    final stats = buildHistoryStats([
      entry(t('a'), playedAt: at(DateTime(2026, 11, 27, 22))),
      entry(t('b'), playedAt: at(DateTime(2026, 11, 27, 23))),
      entry(t('c'), playedAt: at(DateTime(2026, 11, 27, 22))),
      entry(t('d'), playedAt: at(DateTime(2026, 11, 26, 9))),
    ], now: now);

    expect(stats.hourCounts24[22], 2);
    expect(stats.hourCounts24[23], 1);
    expect(stats.hourCounts24[9], 1);
    expect(stats.peakHour, 22);
  });

  test('empty entries produce a zero snapshot without crashing', () {
    final stats = buildHistoryStats(const [], now: now);
    expect(stats.totalSongs, 0);
    expect(stats.totalPlays, 0);
    expect(stats.listenedMs, 0);
    expect(stats.replayPercent, 0);
    expect(stats.peakHour, -1);
    expect(stats.topArtists, isEmpty);
    expect(stats.topSongs, isEmpty);
    expect(stats.topAlbum, isNull);
    expect(stats.calendarDays, hasLength(35));
    expect(stats.calendarSongs, 0);
  });
}
