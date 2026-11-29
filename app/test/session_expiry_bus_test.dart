import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/core/session/session_expiry_bus.dart';
import 'package:overtone/core/source/music_platform.dart';

void main() {
  late SessionExpiryBus bus;

  setUp(() {
    bus = SessionExpiryBus();
  });

  test('同一源在 resolve 前重复上报只算一次', () {
    expect(bus.report(MusicPlatform.kugou, '20017'), isTrue);
    expect(bus.report(MusicPlatform.kugou, '20017'), isFalse);
    expect(bus.pending, {MusicPlatform.kugou: '20017'});
  });

  test('resolve 之后同源可以再次上报', () {
    bus.report(MusicPlatform.kugou, '20017');
    bus.resolve(MusicPlatform.kugou);

    expect(bus.pending, isEmpty);
    expect(bus.report(MusicPlatform.kugou, '20018'), isTrue);
  });

  test('不同源互不影响，监听者按上报顺序收到通知', () async {
    final received = expectLater(
      bus.stream,
      emitsInOrder([
        isA<SessionExpiredNotice>().having(
          (n) => n.platform,
          'platform',
          MusicPlatform.kugou,
        ),
        isA<SessionExpiredNotice>().having(
          (n) => n.platform,
          'platform',
          MusicPlatform.netease,
        ),
      ]),
    );

    bus.report(MusicPlatform.kugou, '20017');
    bus.report(MusicPlatform.netease, '301');

    await received;
  });
}