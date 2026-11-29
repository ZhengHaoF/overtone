// 真实探针：对比扫码 unikey/轮询的 type 取值（1 vs 3）。
//
// 用法：flutter test test_live/netease_qr_probe_test.dart
//
// 背景：应用里扫码被服务端以 8821「请切换其他登录方式或升级新版本再试」拒绝，
// 参考实现（api-enhanced module/login_qr_key.js / login_qr_check.js）用的是
// `type: 3`，本仓用的是 `type: 1` + `noCheckToken: true`。
@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/core/api/netease/netease_client.dart';

void main() {
  setUpAll(() => HttpOverrides.global = null);

  Future<void> probe(int type, {bool noCheckToken = false}) async {
    final client = NeteaseClient();
    final createParams = <String, dynamic>{'type': type};
    if (noCheckToken) createParams['noCheckToken'] = true;
    final raw = await client.callWeApi(
      '/weapi/login/qrcode/unikey',
      createParams,
    );
    final key = RegExp(r'"unikey"\s*:\s*"([^"]+)"').firstMatch(raw)?.group(1);
    // ignore: avoid_print
    print('[type=$type noCheckToken=$noCheckToken] unikey code=${NeteaseClient.bodyCode(raw)} '
        'key=${key == null ? 'MISSING' : '${key.substring(0, 8)}…'}');
    if (key == null) {
      // ignore: avoid_print
      print('    raw=${raw.length > 160 ? raw.substring(0, 160) : raw}');
      return;
    }
    for (var i = 0; i < 2; i++) {
      final poll = await client.callWeApi(
        '/weapi/login/qrcode/client/login',
        {'key': key, 'type': type},
      );
      final code = NeteaseClient.bodyCode(poll);
      final msg = RegExp(r'"message"\s*:\s*"([^"]*)"')
              .firstMatch(poll)
              ?.group(1) ??
          '';
      // ignore: avoid_print
      print('    poll[$i] code=$code msg=$msg');
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }

  test('扫码 type=1（当前实现）', () async => probe(1, noCheckToken: true));
  test('扫码 type=3（参考实现）', () async => probe(3));
  test('扫码 type=3 + noCheckToken', () async => probe(3, noCheckToken: true));
}