import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/core/models/track.dart';
import 'package:overtone/core/source/music_platform.dart';
import 'package:overtone/features/player/intelligent_queue.dart';

Track _t(String id) => Track(
  id: id,
  name: 'song-$id',
  artist: 'artist',
  album: 'album',
  coverUrl: 'https://example.com/$id.jpg',
  durationMs: 1000,
  platform: MusicPlatform.netease,
);

void main() {
  late DateTime now;

  setUp(() {
    now = DateTime(2026, 11, 29, 12);
  });

  IntelligentQueueEngine build(
    Future<List<Track>> Function({
      required Track seed,
      required String playlistId,
      int count,
    })
    fetch, {
    Duration cooldown = const Duration(seconds: 60),
  }) => IntelligentQueueEngine(
    fetch: fetch,
    cooldown: cooldown,
    clock: () => now,
  );

  test('正常续流：去重后只返回新曲', () async {
    final engine = build(
      ({required seed, required playlistId, count = 3}) async =>
          [_t('1'), _t('2'), _t('3')],
    );
    final fresh = await engine.refill(
      seed: _t('0'),
      playlistId: '2412580948',
      queue: [_t('0'), _t('1')],
    );
    expect(fresh.map((t) => t.id), ['2', '3']);
    expect(engine.status, IntelligentQueueStatus.idle);
  });

  test('shouldRefill：未播 > 阈值 / 冷却中 都不该拉', () async {
    final engine = build(
      ({required seed, required playlistId, count = 3}) async => const [],
    );
    expect(engine.shouldRefill(remaining: 3), isFalse);
    expect(engine.shouldRefill(remaining: 1), isTrue);

    await engine.refill(seed: _t('0'), playlistId: '1', queue: const []);
    expect(engine.status, IntelligentQueueStatus.coolingDown);
    expect(engine.shouldRefill(remaining: 0), isFalse);

    // 冷却过期后恢复
    now = now.add(const Duration(seconds: 61));
    expect(engine.status, IntelligentQueueStatus.idle);
  });

  test('冷却期内不重复请求', () async {
    var calls = 0;
    final engine = build(
      ({required seed, required playlistId, count = 3}) async {
        calls += 1;
        throw StateError('boom');
      },
    );
    await engine.refill(seed: _t('0'), playlistId: '1', queue: const []);
    await engine.refill(seed: _t('0'), playlistId: '1', queue: const []);
    await engine.refill(seed: _t('0'), playlistId: '1', queue: const []);
    expect(calls, 1, reason: '冷却期内不应再次发起请求');
  });

  test('拉取抛错：不向上抛，进入冷却（续流是旁路）', () async {
    final engine = build(
      ({required seed, required playlistId, count = 3}) async =>
          throw StateError('network'),
    );
    final fresh = await engine.refill(
      seed: _t('0'),
      playlistId: '1',
      queue: const [],
    );
    expect(fresh, isEmpty);
    expect(engine.status, IntelligentQueueStatus.coolingDown);
  });

  test('连续空响应 3 次 → exhausted，之后不再请求', () async {
    var calls = 0;
    final engine = build(
      ({required seed, required playlistId, count = 3}) async {
        calls += 1;
        return const [];
      },
    );
    for (var i = 0; i < 3; i++) {
      await engine.refill(seed: _t('0'), playlistId: '1', queue: const []);
      now = now.add(const Duration(seconds: 61)); // 跳过冷却
    }
    expect(engine.status, IntelligentQueueStatus.exhausted);
    expect(engine.consecutiveEmpty, 3);

    final before = calls;
    final fresh = await engine.refill(
      seed: _t('0'),
      playlistId: '1',
      queue: const [],
    );
    expect(fresh, isEmpty);
    expect(calls, before, reason: 'exhausted 后不应再请求');

    engine.reset();
    expect(engine.status, IntelligentQueueStatus.idle);
  });

  test('全是重复曲：批量 3 → 5，两次仍重复则计入空响应', () async {
    var lastCount = 0;
    final engine = build(
      ({required seed, required playlistId, count = 3}) async {
        lastCount = count;
        return [_t('1'), _t('2')];
      },
    );
    final queue = [_t('1'), _t('2')];

    await engine.refill(seed: _t('0'), playlistId: '1', queue: queue);
    expect(lastCount, 3);
    expect(engine.currentCount, 5, reason: '全重复后应上调批量');
    expect(engine.consecutiveEmpty, 0);

    now = now.add(const Duration(seconds: 61));
    await engine.refill(seed: _t('0'), playlistId: '1', queue: queue);
    expect(engine.consecutiveEmpty, 1, reason: '第二次仍全重复 → 记一次空');
  });

  test('服务端不认 count：单次追加封顶 maxAppend', () async {
    // 实测 count=3 时服务端回 146 条，引擎必须自己封顶。
    final engine = build(
      ({required seed, required playlistId, count = 3}) async => [
        for (var i = 0; i < 50; i++) _t('x$i'),
      ],
    );
    final fresh = await engine.refill(
      seed: _t('0'),
      playlistId: '1',
      queue: const [],
    );
    expect(fresh, hasLength(30), reason: '默认上限 30');
    expect(fresh.first.id, 'x0');
  });

  test('disable 后彻底不再续流（登录失效场景）', () async {
    final engine = build(
      ({required seed, required playlistId, count = 3}) async => [_t('9')],
    );
    engine.disable();
    expect(engine.status, IntelligentQueueStatus.disabled);
    expect(engine.shouldRefill(remaining: 0), isFalse);
    final fresh = await engine.refill(
      seed: _t('0'),
      playlistId: '1',
      queue: const [],
    );
    expect(fresh, isEmpty);
  });
}