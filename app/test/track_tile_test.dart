import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/core/models/track.dart';
import 'package:overtone/shared/widgets/common.dart';

/// 「我喜欢」对齐 EchoMusic 后 TrackTile 的行内容契约：
/// 序号 + 专辑列 + 时长与行尾操作按钮（红心/删除）共存。
Track _track({String album = '精选辑', int durationMs = 213000}) => Track(
      id: 't1',
      name: '测试歌曲',
      artist: '歌手',
      album: album,
      // 非 URL seed：CoverBox 走确定性占位，测试里不打网络。
      coverUrl: 'seed-t1',
      durationMs: durationMs,
    );

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1200, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('showAlbum rows keep the duration next to a trailing action',
      (tester) async {
    // 我喜欢酷狗行：行尾红心按钮（trailing）原先会把时长整个吞掉。
    await _pump(
      tester,
      TrackTile(
        track: _track(),
        index: 1,
        showAlbum: true,
        trailing: IconButton(
          icon: const Icon(Icons.favorite_rounded),
          onPressed: () {},
        ),
      ),
    );

    expect(find.text('1'), findsOneWidget, reason: '序号列可见');
    expect(find.text('精选辑'), findsOneWidget, reason: '专辑名必须可见');
    expect(find.text('03:33'), findsOneWidget, reason: 'trailing 不得吞掉时长');
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
  });

  testWidgets('durationMs == 0 shows no 00:00 placeholder in album rows',
      (tester) async {
    await _pump(
      tester,
      TrackTile(track: _track(durationMs: 0), showAlbum: true),
    );

    expect(find.text('00:00'), findsNothing,
        reason: '无时长的曲目（B 站本地红心等）不出 00:00');
    expect(find.text('精选辑'), findsOneWidget);
  });

  testWidgets('album-less track still shows duration in album rows',
      (tester) async {
    await _pump(
      tester,
      TrackTile(track: _track(album: ''), showAlbum: true),
    );

    expect(find.text('03:33'), findsOneWidget, reason: '无专辑不连带丢时长');
  });
}
