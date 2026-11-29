import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:overtone/core/api/netease/netease_xeapi.dart';

/// 期望值由 `tool/gen_xeapi_vectors.mjs`（纯 node 内置 crypto，口径同
/// api-enhanced `util/crypto.js`）生成。
void main() {
  group('X25519（RFC 7748 向量）', () {
    Uint8List hex(String s) => NeteaseXeapi.hexToBytes(s);

    test('§5.2 向量 1', () {
      final out = X25519.scalarMult(
        hex(
          'a546e36bf0527c9d3b16154b82465edd62144c0ac1fc5a18506a2244ba449ac4',
        ),
        hex(
          'e6db6867583030db3594c1a424b15f7c726624ec26b3353b10a903a6d0ab1c4c',
        ),
      );
      expect(
        NeteaseXeapi.bytesToHex(out),
        'c3da55379de9c6908e94ea4df28d084f32eccf03491c71f754b4075577a28552',
      );
    });

    test('§5.2 向量 2', () {
      final out = X25519.scalarMult(
        hex(
          '4b66e9d4d1b4673c5ad22691957d6af5c11b6421e0ea01d42ca4169e7918ba0d',
        ),
        hex(
          'e5210f12786811d3f4b7959d0538ae2c31dbe7106fc03c3efc4cd549c715a493',
        ),
      );
      expect(
        NeteaseXeapi.bytesToHex(out),
        '95cbde9476e8907d7aade45cb4b873f88b595a68799fa152e6f8f7647aac7957',
      );
    });

    test('§6.1 Alice / Bob 公钥与共享密钥', () {
      final alicePriv = hex(
        '77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a',
      );
      final bobPriv = hex(
        '5dab087e624a8a4b79e17f8b83800ee66f3bb1292618b6fd1c2f8b27ff88e0eb',
      );
      final alicePub = X25519.scalarMultBase(alicePriv);
      final bobPub = X25519.scalarMultBase(bobPriv);
      expect(
        NeteaseXeapi.bytesToHex(alicePub),
        '8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a',
      );
      expect(
        NeteaseXeapi.bytesToHex(bobPub),
        'de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f',
      );
      expect(
        NeteaseXeapi.bytesToHex(X25519.scalarMult(alicePriv, bobPub)),
        NeteaseXeapi.bytesToHex(X25519.scalarMult(bobPriv, alicePub)),
      );
      expect(
        NeteaseXeapi.bytesToHex(X25519.scalarMult(alicePriv, bobPub)),
        '4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742',
      );
    });
  });

  group('xeapi 对齐向量', () {
    test('sign = HMAC-SHA256(signKey 字符串, timestamp+nonce) → base64', () {
      expect(
        NeteaseXeapi.sign('1700000000000', '1234567890123456'),
        'AfwKXk83sQ/wAKzoswSsn7/DgRvQ6zfI4O5eOSKnkIA=',
      );
    });

    test('deriveAesKey = HKDF-SHA256(shared) → 16 字节', () {
      final shared = NeteaseXeapi.hexToBytes(
        '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f',
      );
      final eph = NeteaseXeapi.hexToBytes(
        'fffefdfcfbfaf9f8f7f6f5f4f3f2f1f0efeeedecebeae9e8e7e6e5e4e3e2e1e0',
      );
      expect(
        NeteaseXeapi.bytesToHex(NeteaseXeapi.deriveAesKey(shared, eph)),
        '9cc98057f358a6c664e9d52609639247',
      );
    });

    test('decryptPublicKey：AES-256-ECB(staticKey) 解 encryptedData', () {
      final state = NeteaseXeapi.decryptPublicKey(
        'CYf92a1oWPtT+9fcYPKplb9V9qLye91c+wSiQTXznMc5P48AIHBxXAiyCbN5v6prMiWNv5sMbUhrlk04XMtjZR2PtEhMWaU283PrGDW+CrMEc3Fk8utvqoWQybJKnu/Q',
      );
      expect(
        state['publicKey'],
        'AQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHyA=',
      );
      expect(state['sk'], 'deadbeefcafe');
      expect(state['version'], '2');
    });

    test('decryptResponse：明文 JSON', () {
      final body = base64.decode(
        '3MUrMBPptmwDj44CflgOzpuxA1wCkTJsO08Mmk9pwYLBnCB5S+SIDCoMlC1LC/XF',
      );
      expect(NeteaseXeapi.decryptResponse(body), {
        'code': 200,
        'data': {'ok': true, 'n': 7},
      });
    });

    test('decryptResponse：gzip 分支（1f 8b 魔数）', () {
      final body = base64.decode(
        'UtqDYh+i5LhGQT4EOiuvVc5e/PVk0gpBsrZVb8lQPUchPVRDfykgS9yzLSIRw5+irU1SAV/BfEa+OEL+PyRfoQ==',
      );
      expect(NeteaseXeapi.decryptResponse(body), {
        'code': 200,
        'data': {'ok': true, 'n': 7},
      });
    });

    test('formEncode 与 URLSearchParams 逐字节一致', () {
      const cases = {
        'x y+z/=': 'x+y%2Bz%2F%3D',
        "!*'()~": '%21*%27%28%29%7E',
        '中文 key': '%E4%B8%AD%E6%96%87+key',
        'a&ampb': 'a%26ampb',
      };
      cases.forEach((input, expected) {
        expect(NeteaseXeapi.formEncode(input), expected, reason: input);
      });
    });

    test('buildPlaintext：字段与 e_r=true 位置', () {
      final plain = jsonDecode(
        NeteaseXeapi.buildPlaintext(
          uri: '/api/register/anonimous',
          data: {'username': 'a b'},
        ),
      ) as Map<String, dynamic>;
      expect(plain['content'], 'username=a+b');
      expect(plain['queryString'], 'e_r=true');
      expect(plain.containsKey('method'), isFalse);
      expect(plain.containsKey('contentType'), isFalse);
    });
  });

  group('S 段可被对端还原', () {
    test('X25519 + HKDF + AES-128-GCM 闭环', () {
      final peerPriv = Uint8List.fromList(
        List.generate(32, (i) => (i * 7 + 3) & 0xff),
      );
      final peerPub = X25519.scalarMultBase(peerPriv);
      final dynamicKey = Uint8List.fromList(List.generate(16, (i) => i + 1));

      final s = NeteaseXeapi.encryptS(
        dynamicKey: dynamicKey,
        publicKeyState: {
          'publicKey': base64.encode(peerPub),
          'sk': 'deadbeef',
          'version': '2',
        },
        os: 'android',
        ephemeralPrivate: Uint8List.fromList(List.generate(32, (i) => 9 - i)),
      );

      expect(s.length, greaterThan(32 + 12 + 16));
      final ephPub = s.sublist(0, 32);
      final nonce = s.sublist(32, 44);
      final sealed = s.sublist(44);

      final shared = X25519.scalarMult(peerPriv, Uint8List.fromList(ephPub));
      final aesKey = NeteaseXeapi.deriveAesKey(
        shared,
        Uint8List.fromList(ephPub),
      );
      final plain = NeteaseXeapi.aesGcmDecrypt(
        key: aesKey,
        nonce: nonce,
        sealed: sealed,
      );
      expect(utf8.decode(plain), '${base64.encode(dynamicKey)}|android|deadbeef');
    });
  });

  group('C / R 组装', () {
    test('R = AES-ECB(staticKey, "{version}|")，C 为 base64url 无填充', () {
      final r = NeteaseXeapi.encrypt(
        uri: '/api/register/anonimous',
        data: {'username': 'x'},
        publicKeyState: {
          'publicKey': base64.encode(X25519.scalarMultBase(Uint8List(32))),
          'sk': 'sk',
          'version': '2',
        },
        sessionKey: Uint8List(16),
      );
      final rPlain = NeteaseXeapi.aesEcbDecrypt(
        NeteaseXeapi.staticKey,
        base64.decode(r['R']!),
      );
      expect(utf8.decode(rPlain), '2|');
      expect(r['C']!.contains('+'), isFalse);
      expect(r['C']!.contains('/'), isFalse);
      expect(r['C']!.contains('='), isFalse);
    });
  });
}