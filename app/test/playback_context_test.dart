import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/features/player/playback_context.dart';

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer();
  });

  tearDown(() => container.dispose());

  test('默认无歌单上下文', () {
    final ctx = container.read(playbackContextProvider);
    expect(ctx.hasPlaylist, isFalse);
    expect(ctx.playlistId, isEmpty);
  });

  test('歌单入口写入后可按 id + origin 读取', () {
    container
        .read(playbackContextProvider.notifier)
        .setPlaylist('2412580948', origin: 'playlist');
    final ctx = container.read(playbackContextProvider);
    expect(ctx.hasPlaylist, isTrue);
    expect(ctx.playlistId, '2412580948');
    expect(ctx.origin, 'playlist');
  });

  test('榜单入口只改 origin，不丢 id', () {
    container
        .read(playbackContextProvider.notifier)
        .setPlaylist('19723756', origin: 'playlist');
    container
        .read(playbackContextProvider.notifier)
        .setPlaylist('19723756', origin: 'rank');
    final ctx = container.read(playbackContextProvider);
    expect(ctx.playlistId, '19723756');
    expect(ctx.origin, 'rank');
  });

  test('空串写入等价于清空（搜索/日推/云盘场景）', () {
    final notifier = container.read(playbackContextProvider.notifier);
    notifier.setPlaylist('2412580948');
    expect(container.read(playbackContextProvider).hasPlaylist, isTrue);

    notifier.setPlaylist('   ');
    expect(container.read(playbackContextProvider).hasPlaylist, isFalse);
  });

  test('clear 幂等：无上下文时不产生新状态', () {
    final notifier = container.read(playbackContextProvider.notifier);
    final before = container.read(playbackContextProvider);
    notifier.clear();
    expect(container.read(playbackContextProvider), before);
  });
}