// 纯 Dart 实测：xeapi 握手 → C/S/R 请求 → 响应解密。
//
// `tool/probe_netease_api.dart` 依赖 Flutter（l10n / 源抽象），`dart run` 编不过；
// 这个脚本只 import `netease_xeapi.dart`（纯 dart:* + crypto + pointycastle），
// 用来单独验证密码学栈与真服务器的兼容性。
//
// 用法：dart run tool/live_xeapi_probe.dart
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:overtone/core/api/netease/netease_xeapi.dart';

const _apiHost = 'interface.music.163.com';
const _xeapiHost = 'interface3.music.163.com';
const _ua =
    'NeteaseMusic/9.5.61.260802021928(9005061);Dalvik/2.1.0 (Linux; U; Android 12; HBN-AL00 Build/cd737a2.0)';

String _hex(int len) {
  const chars = '0123456789ABCDEF';
  final rnd = Random.secure();
  return List.generate(len, (_) => chars[rnd.nextInt(16)]).join();
}

String get _buildver =>
    '${DateTime.now().millisecondsSinceEpoch}'.substring(0, 10);

Future<({int status, List<int> bytes, Map<String, String> headers})> _post(
  String host,
  String path,
  String form, {
  required Map<String, String> headers,
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final req = await client.postUrl(Uri.parse('https://$host$path'));
    headers.forEach(req.headers.set);
    req.headers.contentType =
        ContentType('application', 'x-www-form-urlencoded', charset: 'utf-8');
    final body = utf8.encode(form);
    req.contentLength = body.length;
    req.add(body);
    final res = await req.close();
    final bytes = <int>[];
    await for (final chunk in res) {
      bytes.addAll(chunk);
    }
    final h = <String, String>{};
    res.headers.forEach((name, values) => h[name.toLowerCase()] = values.join(','));
    return (status: res.statusCode, bytes: bytes, headers: h);
  } finally {
    client.close(force: true);
  }
}

Future<void> main() async {
  final deviceId = _hex(52);
  final nonce = List.generate(16, (_) => Random.secure().nextInt(10)).join();
  final timestamp = '${DateTime.now().millisecondsSinceEpoch}';

  print('== step 1: /api/bsr/sk/get ==');
  final ts0 = DateTime.now();
  final handshakeForm = {
    'appVersion': NeteaseXeapi.appVersion,
    'currentKeyVersion': '',
    'deviceId': deviceId,
    'nonce': nonce,
    'os': 'android',
    'requestType': 'active',
    'signature': NeteaseXeapi.sign(timestamp, nonce),
    't1': '',
    't2': '',
    'timestamp': timestamp,
    'uid': '',
  }.entries
      .map((e) =>
          '${NeteaseXeapi.formEncode(e.key)}=${NeteaseXeapi.formEncode(e.value)}')
      .join('&');

  final hs = await _post(
    _apiHost,
    '/api/bsr/sk/get',
    handshakeForm,
    headers: {'User-Agent': _ua, 'Cookie': 'deviceId=$deviceId'},
  );
  print('status=${hs.status} ms=${DateTime.now().difference(ts0).inMilliseconds}');
  final hsBody = jsonDecode(utf8.decode(hs.bytes)) as Map<String, dynamic>;
  print('body.code=${hsBody['code']} keys=${hsBody.keys.join(',')}');
  final payload = hsBody['data'] as Map<String, dynamic>?;
  if (payload == null) {
    print('FAIL: 无 data，原文=${utf8.decode(hs.bytes).substring(0, 200)}');
    return;
  }
  print('data keys=${payload.keys.join(',')}');
  print('data.code=${payload['code']} data.message=${payload['message']}');
  print('RAW=${utf8.decode(hs.bytes)}');
  final signature = payload['signature'];
  final respTs = payload['timestamp'];
  if (signature != null) {
    final ok = NeteaseXeapi.sign('$respTs', nonce) == signature;
    print('验签=${ok ? 'PASS' : 'FAIL'}');
  } else {
    print('验签=SKIP（响应无 signature）');
  }
  final encrypted = payload['encryptedData'] as String?;
  if (encrypted == null) {
    print('FAIL: 无 encryptedData');
    return;
  }
  final state = NeteaseXeapi.decryptPublicKey(encrypted);
  print('公钥解密=PASS keys=${state.keys.join(',')} '
      'pubLen=${base64.decode(state['publicKey'] as String).length} '
      'version=${state['version']}');

  print('== step 2: /xeapi/music/dislike/get（C/S/R 全链） ==');
  final enc = NeteaseXeapi.encrypt(
    uri: '/api/music/dislike/get',
    data: const {},
    publicKeyState: state,
  );
  final ts1 = DateTime.now();
  final res = await _post(
    _xeapiHost,
    '/xeapi/music/dislike/get',
    enc.entries
        .map((e) =>
            '${NeteaseXeapi.formEncode(e.key)}=${NeteaseXeapi.formEncode(e.value)}')
        .join('&'),
    headers: {
      'User-Agent': _ua,
      'X-Client-Enc-State': 'ENCRYPTED',
      'x-aeapi': 'true',
      'x-deviceid': deviceId,
      'x-os': 'android',
      'x-osver': '16',
      'x-appver': '9.1.65',
      'x-sdeviceid': deviceId,
      'x-buildver': _buildver,
      'Cookie': 'os=android; osver=16; appver=9.1.65; '
          'buildver=$_buildver; deviceId=$deviceId; sDeviceId=$deviceId',
    },
  );
  print('status=${res.status} bytes=${res.bytes.length} '
      'ms=${DateTime.now().difference(ts1).inMilliseconds} '
      'session=${res.headers['x-encr-ssid'] != null}');
  if (res.bytes.isEmpty) {
    print('FAIL: 空响应');
    return;
  }
  try {
    final decoded = NeteaseXeapi.decryptResponse(res.bytes);
    print('响应解密=PASS code=${decoded['code']} '
        'keys=${decoded.keys.take(8).join(',')}');
    print('sample=${jsonEncode(decoded).substring(0, min(240, jsonEncode(decoded).length))}');
  } catch (e) {
    print('响应解密=FAIL $e');
    print('原始前 120 字节(hex)=${NeteaseXeapi.bytesToHex(res.bytes.take(120).toList())}');
  }
}