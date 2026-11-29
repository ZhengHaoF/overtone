// 真实探针：定位扫码轮询返回 8821 的具体原因（头 / cookie 隔离 / chainId）。
//
// 用法：flutter test test_live/netease_qr_headers_probe_test.dart
//
// 已知：
//  - 裸 callWeApi（无自定义头）→ 801 等待扫码 ✓
//  - 应用路径 createQrSession + pollQrLogin → 8821 ✗
// 这里用同一把 key 逐个变量隔离。
@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/core/api/netease/netease_client.dart';

Map<String, String> _qrHeaders() => {
  'User-Agent':
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 '
          '(KHTML, like Gecko) Chrome/149.0.0.0 Safari/537.36 Edg/149.0.0.0',
  'x-os': 'web',
  'x-channelsource': 'undefined',
  'nm-gcore-status': '1',
};

String _codeOf(String raw) {
  final code = NeteaseClient.bodyCode(raw);
  final msg =
      RegExp(r'"(?:message|msg)"\s*:\s*"([^"]*)"').firstMatch(raw)?.group(1) ??
      '';
  return 'code=$code msg=$msg';
}

void main() {
  setUpAll(() => HttpOverrides.global = null);

  test('A. 应用路径（createQrSession + pollQrLogin）', () async {
    final client = NeteaseClient();
    final session = await client.createQrSession();
    final poll = await client.pollQrLogin(session);
    // ignore: avoid_print
    print('[A 应用路径] ${poll.code} ${poll.message}');
  }, timeout: const Timeout(Duration(seconds: 40)));

  test('B. 应用路径建码 + 裸轮询（无自定义头，走持久化 cookie）', () async {
    final client = NeteaseClient();
    final session = await client.createQrSession();
    final raw = await client.callWeApi(
      '/weapi/login/qrcode/client/login',
      {'key': session.key, 'type': 1},
    );
    // ignore: avoid_print
    print('[B 裸轮询] ${_codeOf(raw)}');
  }, timeout: const Timeout(Duration(seconds: 40)));

  test('C. 裸建码 + 带 x-loginmethod 轮询', () async {
    final client = NeteaseClient();
    final raw = await client.callWeApi(
      '/weapi/login/qrcode/unikey',
      {'type': 1},
    );
    final key = RegExp(r'"unikey"\s*:\s*"([^"]+)"').firstMatch(raw)?.group(1);
    final poll = await client.callWeApi(
      '/weapi/login/qrcode/client/login',
      {'key': key, 'type': 1},
      extraHeaders: {'x-loginmethod': 'QrCode'},
    );
    // ignore: avoid_print
    print('[C 带 x-loginmethod] ${_codeOf(poll)}');
  }, timeout: const Timeout(Duration(seconds: 40)));

  test('D. 裸建码 + 全套 qrHeaders + chainId 轮询', () async {
    final client = NeteaseClient();
    final raw = await client.callWeApi(
      '/weapi/login/qrcode/unikey',
      {'type': 1},
    );
    final key = RegExp(r'"unikey"\s*:\s*"([^"]+)"').firstMatch(raw)?.group(1);
    final chainId = NeteaseClient.buildLoginChainId();
    final poll = await client.callWeApi(
      '/weapi/login/qrcode/client/login',
      {'key': key, 'type': 1},
      extraHeaders: {
        ..._qrHeaders(),
        'x-loginmethod': 'QrCode',
        'x-login-chain-id': chainId,
      },
    );
    // ignore: avoid_print
    print('[D 全套头+chainId] ${_codeOf(poll)}');
  }, timeout: const Timeout(Duration(seconds: 40)));
}