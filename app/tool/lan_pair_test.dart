// 车机端配对协议的离线验证脚本（不参与 App 构建）。
//
//   dart run tool/lan_pair_test.dart            # 走 127.0.0.1:9527（需 adb forward）
//   dart run tool/lan_pair_test.dart <host>
//
// 验证：challenge(proto2) → pair_req → pair_ok → 重连 hello(tokenHash) → hello_ack
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

const clientId = 'testcar0001';

Future<void> main(List<String> args) async {
  final host = args.isNotEmpty ? args[0] : '127.0.0.1';
  final port = args.length > 1 ? int.parse(args[1]) : 9527;

  // ---- 第一次：配对 ----
  var ws = await WebSocket.connect('ws://$host:$port');
  print('[test] connected (pair phase)');
  final pairResult = Completer<Map<String, dynamic>>();
  late StreamSubscription sub;
  sub = ws.listen((raw) {
    final m = jsonDecode(raw as String) as Map<String, dynamic>;
    final type = m['type'] as String?;
    final data = (m['data'] as Map?)?.cast<String, dynamic>() ?? {};
    print('[test] <- $type $data');
    if (type == 'challenge') {
      final proto = (data['proto'] as num?)?.toInt() ?? 1;
      if (proto < 2) {
        pairResult.completeError('server speaks proto $proto, expected 2');
        return;
      }
      expectNonce = data['nonce'] as String;
      ws.add(jsonEncode({
        'type': 'pair_req',
        'seq': 1,
        'ts': DateTime.now().millisecondsSinceEpoch,
        'data': {
          'proto': 2,
          'device': 'testcar',
          'clientId': clientId,
          'name': 'TEST-CAR',
        },
      }));
    } else if (type == 'pair_ok') {
      pairResult.complete(data);
    } else if (type == 'pair_nak') {
      pairResult.completeError('pair_nak: ${data['reason']}');
    }
  });
  final paired = await pairResult.future.timeout(const Duration(seconds: 8));
  await sub.cancel();
  await ws.close();
  print('[test] paired, secret=${paired['secret']}');

  // ---- 第二次：用 secret 认证 ----
  ws = await WebSocket.connect('ws://$host:$port');
  print('[test] connected (auth phase)');
  final authResult = Completer<Map<String, dynamic>>();
  late StreamSubscription sub2;
  sub2 = ws.listen((raw) {
    final m = jsonDecode(raw as String) as Map<String, dynamic>;
    final type = m['type'] as String?;
    final data = (m['data'] as Map?)?.cast<String, dynamic>() ?? {};
    print('[test] <- $type $data');
    if (type == 'challenge') {
      final nonce = data['nonce'] as String;
      final hash = sha256.convert(utf8.encode('${paired['secret']}$nonce')).toString();
      ws.add(jsonEncode({
        'type': 'hello',
        'seq': 1,
        'ts': DateTime.now().millisecondsSinceEpoch,
        'data': {
          'proto': 2,
          'device': 'testcar',
          'clientId': clientId,
          'tokenHash': hash,
        },
      }));
    } else if (type == 'hello_ack') {
      authResult.complete(data);
    } else if (type == 'hello_nak') {
      authResult.completeError('hello_nak: ${data['reason']}');
    }
  });
  await authResult.future.timeout(const Duration(seconds: 8));
  print('[test] PASS: pair + auth ok');
  await sub2.cancel();
  await ws.close();
  exit(0);
}

String? expectNonce;
