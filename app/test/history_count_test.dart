import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/core/models/track.dart';
import 'package:overtone/core/source/music_platform.dart';
import 'package:overtone/data/storage/overtone_db.dart';

/// Play-history counting backs the「最近播放」badge on the profile page.
/// A plain `loadHistoryAsync().length` would drag up to 1000 tracks through
/// Dart objects just to render one number, so the count goes to SQL.
void main() {
  late OvertoneDb db;

  setUp(() => db = OvertoneDb.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  Track t(String id) => Track(
        id: id,
        name: 'name $id',
        artist: 'artist',
        album: 'album',
        coverUrl: '',
        durationMs: 1000,
      );

  test('countHistory is 0 on an empty database', () async {
    expect(await db.countHistory(), 0);
  });

  test('countHistory matches the sealed history length', () async {
    for (final id in ['a', 'b', 'c']) {
      await db.recordPlay(t(id));
    }
    expect(await db.countHistory(), 3);
    expect(await db.countHistory(), (await db.readHistory()).length);
  });

  test('replaying a track does not inflate the count', () async {
    await db.recordPlay(t('a'));
    await db.recordPlay(t('b'));
    await db.recordPlay(t('a'));
    // recordPlay upserts: 同曲仍是一行，playCount +1，不增加条目数。
    expect(await db.countHistory(), 2);
  });

  test('countHistory reflects clearAll', () async {
    await db.recordPlay(t('a'));
    expect(await db.countHistory(), 1);
    await db.clearAll();
    expect(await db.countHistory(), 0);
  });

  test('history is capped at 1000 rows by recordPlay', () async {
    for (var i = 0; i < 1005; i++) {
      await db.recordPlay(t('t$i'));
    }
    expect(await db.countHistory(), 1000);
  });

  group('v4 play count and listen time', () {
    test('recordPlay increments playCount on replay', () async {
      await db.recordPlay(t('a'));
      await db.recordPlay(t('a'));
      final entries = await db.readHistoryEntries();
      expect(entries, hasLength(1));
      expect(entries.single.playCount, 2);
      expect(entries.single.listenedMs, 0);
    });

    test('addListenTime accumulates entry and lifetime total', () async {
      await db.recordPlay(t('a'));
      await db.addListenTime('a', MusicPlatform.kugou, 1500);
      await db.addListenTime('a', MusicPlatform.kugou, 2500);
      final entries = await db.readHistoryEntries();
      expect(entries.single.listenedMs, 4000);
      expect(await db.readListenTotalMs(), 4000);
    });

    test('listen total survives clearHistory but not clearAll', () async {
      await db.recordPlay(t('a'));
      await db.addListenTime('a', MusicPlatform.kugou, 1000);
      await db.clearHistory();
      expect(await db.countHistory(), 0);
      expect(await db.readListenTotalMs(), 1000);
      await db.clearAll();
      expect(await db.readListenTotalMs(), 0);
    });

    test('addListenTime without a history row only feeds the total', () async {
      await db.addListenTime('ghost', MusicPlatform.kugou, 700);
      expect(await db.readListenTotalMs(), 700);
      expect(await db.countHistory(), 0);
    });
  });
}
