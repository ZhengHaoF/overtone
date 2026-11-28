import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models/track.dart';
import '../../core/source/music_platform.dart';
import 'track_metadata.dart';

part 'overtone_db.g.dart';

/// One row of the current play queue (ordered by [position]).
class QueueTracks extends Table {
  TextColumn get trackMetadata => text().withDefault(const Constant('{}'))();
  IntColumn get position => integer()();
  TextColumn get trackId => text()();
  TextColumn get name => text()();
  TextColumn get artist => text()();
  TextColumn get album => text()();
  TextColumn get coverUrl => text()();
  IntColumn get durationMs => integer()();
  TextColumn get hash => text()();
  TextColumn get albumId => text()();
  TextColumn get mixSongId => text()();
  TextColumn get quality => text()();
  BoolColumn get isVip => boolean()();

  /// MusicPlatform.wireName；旧库迁移默认 kugou。
  TextColumn get platformName => text().withDefault(const Constant('kugou'))();

  @override
  Set<Column> get primaryKey => {position};
}

/// Singleton row (id=0): queue index + loop mode.
class QueueMeta extends Table {
  IntColumn get id => integer()();
  IntColumn get currentIndex => integer()();
  TextColumn get mode => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Play history, newest first via [playedAt].
class HistoryTracks extends Table {
  TextColumn get trackMetadata => text().withDefault(const Constant('{}'))();
  IntColumn get playedAt => integer()();
  TextColumn get trackId => text()();
  TextColumn get name => text()();
  TextColumn get artist => text()();
  TextColumn get album => text()();
  TextColumn get coverUrl => text()();
  IntColumn get durationMs => integer()();
  TextColumn get hash => text()();
  TextColumn get albumId => text()();
  TextColumn get mixSongId => text()();
  TextColumn get quality => text()();
  BoolColumn get isVip => boolean()();

  /// MusicPlatform.wireName；旧库迁移默认 kugou。
  TextColumn get platformName => text().withDefault(const Constant('kugou'))();

  /// 本地累计播放次数（同曲重播 +1；老库迁移默认 1）。
  IntColumn get playCount => integer().withDefault(const Constant(1))();

  /// 本地累计实听毫秒（实听结算周期入账；老数据从 0 起算）。
  IntColumn get listenedMs => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {playedAt, platformName, trackId};
}

/// 终身实听时长聚合（单行 id=0）。独立于 [HistoryTracks]：历史裁剪 /
/// 单条删除 / 清空历史都不动它，数字只增不减（对齐 EchoMusic 独立
/// 聚合存储：不随历史裁剪、单条删除或清空历史而减少）。
class ListenTotals extends Table {
  IntColumn get id => integer()();
  IntColumn get totalMs => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

class HistoryEntry {
  const HistoryEntry({
    required this.track,
    required this.playedAt,
    this.playCount = 1,
    this.listenedMs = 0,
  });

  final Track track;

  /// 最后播放时间戳（ms）。
  final int playedAt;

  /// 本地累计播放次数。
  final int playCount;

  /// 本地累计实听毫秒。
  final int listenedMs;
}

Track _trackFrom({
  required String id,
  required String name,
  required String artist,
  required String album,
  required String coverUrl,
  required int durationMs,
  required String hash,
  required String albumId,
  required String mixSongId,
  required String quality,
  required bool isVip,
  String platformName = 'kugou',
  String trackMetadata = '{}',
}) {
  return decodeTrackMetadata(
    Track(
      id: id,
      name: name,
      artist: artist,
      album: album,
      coverUrl: coverUrl,
      durationMs: durationMs,
      platform: MusicPlatform.fromWire(platformName),
      hash: hash,
      albumId: albumId,
      mixSongId: mixSongId,
      quality: quality,
      isVip: isVip,
    ),
    trackMetadata,
  );
}

Track _prefsTrack(Map<String, dynamic> j) => _trackFrom(
  id: j['id']?.toString() ?? '',
  name: j['name']?.toString() ?? '',
  artist: j['artist']?.toString() ?? '',
  album: j['album']?.toString() ?? '',
  coverUrl: j['coverUrl']?.toString() ?? '',
  durationMs: (j['durationMs'] as num?)?.toInt() ?? 0,
  hash: j['hash']?.toString() ?? '',
  albumId: j['albumId']?.toString() ?? '',
  mixSongId: j['mixSongId']?.toString() ?? '',
  quality: j['quality']?.toString() ?? 'SQ',
  isVip: j['isVip'] == true,
  platformName: j['platform']?.toString() ?? 'kugou',
);

List<Track> _decodePrefsList(String? raw) {
  if (raw == null || raw.isEmpty) return const [];
  try {
    final list = (jsonDecode(raw) as List)
        .whereType<Map>()
        .map((e) {
          return _prefsTrack(Map<String, dynamic>.from(e));
        })
        .where((t) => t.id.isNotEmpty || t.hash.isNotEmpty)
        .toList();
    return list;
  } catch (_) {
    return const [];
  }
}

@DriftDatabase(tables: [QueueTracks, QueueMeta, HistoryTracks, ListenTotals])
class OvertoneDb extends _$OvertoneDb {
  OvertoneDb([QueryExecutor? executor]) : super(executor ?? _open());

  OvertoneDb.forTesting(super.executor);

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(queueTracks, queueTracks.platformName);
        await m.addColumn(historyTracks, historyTracks.platformName);
      }
      if (from < 3) {
        await m.addColumn(queueTracks, queueTracks.trackMetadata);
        // Rebuild to add metadata and include platform in the primary key.
        // v4 新增的 playCount/listenedMs 必须一并声明在 newColumns 里——
        // TableMigration 按当前 schema 整表重建，漏声明的列会在数据搬运
        // SELECT 里引用老表不存在的列（no such column）。
        await m.alterTable(
          TableMigration(
            historyTracks,
            newColumns: [
              historyTracks.trackMetadata,
              historyTracks.playCount,
              historyTracks.listenedMs,
            ],
          ),
        );
      }
      if (from < 4) {
        // 听歌统计改造：历史条目补 playCount/listenedMs（老数据按 1 次/0ms
        // 起算），新增终身实听聚合表。v1/v2 老库在上面的整表重建里已带上
        // 新列，再 addColumn 会撞重复；v3 老库未经重建，需要补列。
        if (from >= 3) {
          await m.addColumn(historyTracks, historyTracks.playCount);
          await m.addColumn(historyTracks, historyTracks.listenedMs);
        }
        await m.createTable(listenTotals);
      }
    },
  );

  static QueryExecutor _open() {
    return LazyDatabase(() async {
      // Linux may not have an XDG Documents directory at all. App data belongs
      // under XDG_DATA_HOME; preserve the established path on other platforms.
      final dir = Platform.isLinux
          ? await getApplicationSupportDirectory()
          : await getApplicationDocumentsDirectory();
      final file = File(p.join(dir.path, 'overtone', 'overtone.sqlite'));
      await file.parent.create(recursive: true);
      return NativeDatabase.createInBackground(file);
    });
  }

  Future<void> writeQueue(List<Track> queue, int index, String mode) async {
    await transaction(() async {
      await delete(queueTracks).go();
      await batch((b) {
        b.insertAll(queueTracks, [
          for (var i = 0; i < queue.length; i++)
            QueueTracksCompanion.insert(
              position: Value(i),
              trackId: queue[i].id,
              name: queue[i].name,
              artist: queue[i].artist,
              album: queue[i].album,
              coverUrl: queue[i].coverUrl,
              durationMs: queue[i].durationMs,
              hash: queue[i].hash,
              albumId: queue[i].albumId,
              mixSongId: queue[i].mixSongId,
              quality: queue[i].quality,
              isVip: queue[i].isVip,
              platformName: Value(queue[i].platform.wireName),
              trackMetadata: Value(encodeTrackMetadata(queue[i])),
            ),
        ]);
      });
      await into(queueMeta).insertOnConflictUpdate(
        QueueMetaCompanion.insert(
          id: const Value(0),
          currentIndex: index,
          mode: mode,
        ),
      );
    });
  }

  Future<({List<Track> queue, int index, String mode})?> readQueue() async {
    final meta = await (select(
      queueMeta,
    )..where((t) => t.id.equals(0))).getSingleOrNull();
    if (meta == null) return null;
    final rows = await (select(
      queueTracks,
    )..orderBy([(t) => OrderingTerm.asc(t.position)])).get();
    if (rows.isEmpty) return null;
    return (
      queue: [
        for (final row in rows)
          _trackFrom(
            id: row.trackId,
            name: row.name,
            artist: row.artist,
            album: row.album,
            coverUrl: row.coverUrl,
            durationMs: row.durationMs,
            hash: row.hash,
            albumId: row.albumId,
            mixSongId: row.mixSongId,
            quality: row.quality,
            isVip: row.isVip,
            platformName: row.platformName,
            trackMetadata: row.trackMetadata,
          ),
      ],
      index: meta.currentIndex,
      mode: meta.mode,
    );
  }

  /// 历史保留上限（对齐 EchoMusic 1000 条；裁剪只动 [HistoryTracks]，
  /// [ListenTotals] 终身累计不受裁剪影响）。
  static const int kHistoryCap = 1000;

  /// 记一次播放：同曲 upsert（playCount +1、playedAt 提到本次，元数据按
  /// 本次刷新；listenedMs 保留由 [addListenTime] 单独入账），新曲插入。
  /// 语义对齐 EchoMusic `recordPlay`：一条历史 = 一首歌，次数累计。
  Future<void> recordPlay(Track track) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await transaction(() async {
      final existing = await (select(historyTracks)..where(
            (t) =>
                t.trackId.equals(track.id) &
                t.platformName.equals(track.platform.wireName),
          ))
          .getSingleOrNull();
      await (delete(historyTracks)..where(
            (t) =>
                t.trackId.equals(track.id) &
                t.platformName.equals(track.platform.wireName),
          ))
          .go();
      await into(historyTracks).insert(
        HistoryTracksCompanion.insert(
          playedAt: now,
          trackId: track.id,
          name: track.name,
          artist: track.artist,
          album: track.album,
          coverUrl: track.coverUrl,
          durationMs: track.durationMs,
          hash: track.hash,
          albumId: track.albumId,
          mixSongId: track.mixSongId,
          quality: track.quality,
          isVip: track.isVip,
          platformName: Value(track.platform.wireName),
          trackMetadata: Value(encodeTrackMetadata(track)),
          playCount: Value((existing?.playCount ?? 0) + 1),
          listenedMs: Value(existing?.listenedMs ?? 0),
        ),
        mode: InsertMode.insertOrReplace,
      );
      await _trimHistory();
    });
  }

  /// 裁剪最旧的历史条目到 [kHistoryCap]。超出量通常只 1 条（每次
  /// recordPlay 最多新增一首），逐行按主键删足够；playedAt 并列时仍精确。
  Future<void> _trimHistory() async {
    final count = await historyTracks.count().getSingle();
    if (count <= kHistoryCap) return;
    final surplus =
        await (select(historyTracks)
              ..orderBy([(t) => OrderingTerm.desc(t.playedAt)])
              ..limit(count - kHistoryCap, offset: kHistoryCap))
            .get();
    for (final row in surplus) {
      await (delete(historyTracks)..where(
            (t) =>
                t.playedAt.equals(row.playedAt) &
                t.platformName.equals(row.platformName) &
                t.trackId.equals(row.trackId),
          ))
          .go();
    }
  }

  /// 实听时长入账：条目 `listenedMs` 与 [ListenTotals] 终身累计同步累加。
  /// 条目可能已被裁剪或删除——此时只累计终身总量（EchoMusic 同口径：
  /// 总时长不随历史裁剪/单条删除/清空历史而减少）。
  Future<void> addListenTime(
    String trackId,
    MusicPlatform platform,
    int listenedMs,
  ) async {
    if (listenedMs <= 0) return;
    await transaction(() async {
      final row = await (select(historyTracks)..where(
            (t) =>
                t.trackId.equals(trackId) &
                t.platformName.equals(platform.wireName),
          ))
          .getSingleOrNull();
      if (row != null) {
        await (update(historyTracks)..where(
              (t) =>
                  t.trackId.equals(trackId) &
                  t.platformName.equals(platform.wireName),
            ))
            .write(
              HistoryTracksCompanion(
                listenedMs: Value(row.listenedMs + listenedMs),
              ),
            );
      }
      final total = await (select(listenTotals)..where(
            (t) => t.id.equals(0),
          ))
          .getSingleOrNull();
      await into(listenTotals).insertOnConflictUpdate(
        ListenTotalsCompanion.insert(
          id: const Value(0),
          totalMs: Value((total?.totalMs ?? 0) + listenedMs),
        ),
      );
    });
  }

  /// 终身实听毫秒（[ListenTotals] 单行聚合；无行 = 0）。
  Future<int> readListenTotalMs() async {
    final row =
        await (select(listenTotals)..where((t) => t.id.equals(0)))
            .getSingleOrNull();
    return row?.totalMs ?? 0;
  }

  Future<List<Track>> readHistory() async {
    final rows = await (select(
      historyTracks,
    )..orderBy([(t) => OrderingTerm.desc(t.playedAt)])).get();
    return [
      for (final row in rows)
        _trackFrom(
          id: row.trackId,
          name: row.name,
          artist: row.artist,
          album: row.album,
          coverUrl: row.coverUrl,
          durationMs: row.durationMs,
          hash: row.hash,
          albumId: row.albumId,
          mixSongId: row.mixSongId,
          quality: row.quality,
          isVip: row.isVip,
          platformName: row.platformName,
          trackMetadata: row.trackMetadata,
        ),
    ];
  }

  Future<List<HistoryEntry>> readHistoryEntries() async {
    final rows = await (select(
      historyTracks,
    )..orderBy([(t) => OrderingTerm.desc(t.playedAt)])).get();
    return [
      for (final row in rows)
        HistoryEntry(
          track: _trackFrom(
            id: row.trackId,
            name: row.name,
            artist: row.artist,
            album: row.album,
            coverUrl: row.coverUrl,
            durationMs: row.durationMs,
            hash: row.hash,
            albumId: row.albumId,
            mixSongId: row.mixSongId,
            quality: row.quality,
            isVip: row.isVip,
            platformName: row.platformName,
            trackMetadata: row.trackMetadata,
          ),
          playedAt: row.playedAt,
          playCount: row.playCount,
          listenedMs: row.listenedMs,
        ),
    ];
  }

  Future<void> clearHistory() async {
    await delete(historyTracks).go();
  }

  Future<void> deleteHistory(
    String trackId, {
    MusicPlatform platform = MusicPlatform.kugou,
  }) async {
    await (delete(historyTracks)..where(
          (t) =>
              t.trackId.equals(trackId) &
              t.platformName.equals(platform.wireName),
        ))
        .go();
  }

  /// Row count only — avoids materialising up to 1000 [Track]s just for a badge.
  Future<int> countHistory() => historyTracks.count().getSingle();

  /// 全量重置（设置页「清除数据」）：连终身实听聚合一起清。
  /// [clearHistory] 只清历史条目、不动聚合，两者口径不同。
  Future<void> clearAll() async {
    await transaction(() async {
      await delete(queueTracks).go();
      await delete(queueMeta).go();
      await delete(historyTracks).go();
      await delete(listenTotals).go();
    });
  }

  /// One-time import from legacy SharedPreferences keys.
  Future<void> migrateFromPrefs(SharedPreferences prefs) async {
    const kQueue = 'player.queue.v1';
    const kIndex = 'player.index.v1';
    const kMode = 'player.mode.v1';
    const kHistory = 'player.history.v1';
    const kMigrated = 'player.drift_migrated.v1';
    if (prefs.getBool(kMigrated) == true) return;

    final hasLegacy =
        prefs.containsKey(kQueue) ||
        prefs.containsKey(kHistory) ||
        prefs.containsKey(kIndex);
    if (!hasLegacy) {
      await prefs.setBool(kMigrated, true);
      return;
    }

    final queue = _decodePrefsList(prefs.getString(kQueue));
    final history = _decodePrefsList(prefs.getString(kHistory));
    if (queue.isNotEmpty) {
      await writeQueue(
        queue,
        prefs.getInt(kIndex) ?? 0,
        prefs.getString(kMode) ?? 'listLoop',
      );
    }
    if (history.isNotEmpty) {
      for (final t in history) {
        await recordPlay(t);
      }
    }
    await prefs.setBool(kMigrated, true);
  }
}
