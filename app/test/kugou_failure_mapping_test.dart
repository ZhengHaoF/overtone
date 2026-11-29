import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/core/source/music_source.dart';
import 'package:overtone/data/sources/kugou/kugou_source.dart';

void main() {
  group('mapKugouFailure 登录态映射', () {
    test('20017 云端歌单鉴权失败 → SessionExpired', () {
      final failure = mapKugouFailure('云端歌单鉴权失败（20017），请退出后重新登录');

      expect(failure, isA<SessionExpired>());
      // 继承 LoginRequired：既有的 `is LoginRequired` 分支仍能兜住。
      expect(failure, isA<LoginRequired>());
    });

    test('20018 登录态无效 → SessionExpired', () {
      expect(mapKugouFailure('登录态无效（20018）'), isA<SessionExpired>());
    });

    test('20028 / SSA 风控 → SessionExpired', () {
      expect(mapKugouFailure('触发安全校验 ssa（20028）'), isA<SessionExpired>());
      expect(mapKugouFailure('SSA'), isA<SessionExpired>());
    });

    test('未登录仍是 LoginRequired，而不是 SessionExpired', () {
      final failure = mapKugouFailure('未登录');

      expect(failure, isA<LoginRequired>());
      expect(failure, isNot(isA<SessionExpired>()));
    });

    test('20006 签名失败仍归 NoPermission', () {
      final failure = mapKugouFailure('签名校验失败（20006）');

      expect(failure, isA<NoPermission>());
      expect(failure, isNot(isA<SessionExpired>()));
    });
  });
}