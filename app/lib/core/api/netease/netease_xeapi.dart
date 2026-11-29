import 'dart:convert';
import 'dart:io' show GZipCodec;
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';

/// xeapi 加密栈：api-enhanced `util/crypto.js`（xeapi 分支）与
/// `util/xeapiKey.js`（`/api/bsr/sk/get` 握手）的 Dart 移植。
///
/// **为什么单独一个文件**：xeapi 不是「换一把密钥」，而是一整套握手：
///
/// 1. 先 `POST {apiDomain}/api/bsr/sk/get` 拿 `encryptedData`，
///    用 [staticKeyHex] 做 AES-256-ECB 解出 `publicKey`（raw 32 字节 X25519）
///    与 `sk`、`version`；
/// 2. 每次请求组 `C / S / R` 三元组：
///    - `C` = `AES-256-ECB(staticKey, midTransform(AES-256-ECB(staticKey, plaintext)))`
///      → **base64url 无填充**；
///    - `S` = X25519(`publicKey`) 临时密钥协商 → HKDF-SHA256 → AES-128-GCM；
///    - `R` = `AES-256-ECB(staticKey, "{version}|{sessionId}")`；
/// 3. 响应是 **裸字节**（arraybuffer）：`AES-256-ECB(eapiKey)` 解密，
///    若前两字节是 `1f 8b` 再 gunzip，最后 JSON 解析；
/// 4. 会话由响应头 `x-encr-ssid` / `x-encr-sskey` 续用。
///
/// pointycastle 3.9.1 只有 GCM / HKDF，**没有 X25519**，故这里自带一份
/// RFC 7748 蒙哥马利阶梯实现（BigInt，非恒定时间——只用于低频握手，不是
/// 长连接密钥派生，可接受；测试用 RFC 7748 §5.2 / §6.1 向量锁死）。
abstract final class NeteaseXeapi {
  /// 32 字节静态密钥（api-enhanced `xeapiStaticKey`，hex）。
  static const String staticKeyHex =
      'ab1d5a430f6bb04a3f01e81ddd72bd916d5ce591248ac128714806d7f8fb1b84';

  /// HMAC-SHA256 签名密钥（api-enhanced `xeapiSignKey`）。
  ///
  /// 当**字符串**使用（`createHmac` 默认按 UTF-8），**不要** base64 解码。
  static const String signKey =
      'mUHCwVNWJbunMqAHf5MImuirT6plvs6VSFW62MGHstFQxhBGdEoIhLItH3djc4+FB/OKty3+lL2rGeoFBpVe5g==';

  /// 响应解密用的 AES 密钥（与 eapi 同一把）。
  static const String eapiKey = 'e82ckenh8dichen8';

  /// 握手请求里的固定 app 版本（api-enhanced 硬编码）。
  static const String appVersion = '9.5.61';

  /// 可注入随机源（单测锁向量用）。
  static Random? debugRandom;

  static Random get _rng => debugRandom ?? Random.secure();

  static Uint8List get staticKey => hexToBytes(staticKeyHex);

  static Uint8List get eapiKeyBytes => Uint8List.fromList(utf8.encode(eapiKey));

  static Uint8List randomBytes(int length) {
    final out = Uint8List(length);
    for (var i = 0; i < length; i++) {
      out[i] = _rng.nextInt(256);
    }
    return out;
  }

  // ── 编解码 ──────────────────────────────────────────────

  static Uint8List hexToBytes(String hex) {
    final out = Uint8List(hex.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      out[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }

  static String bytesToHex(List<int> bytes) => bytes
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();

  static String base64NoPad(List<int> bytes) =>
      base64.encode(bytes).replaceAll('=', '');

  static String base64UrlNoPad(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');

  // ── AES ────────────────────────────────────────────────

  static Uint8List aesEcbEncrypt(List<int> key, List<int> plain) {
    final cipher = PaddedBlockCipherImpl(PKCS7Padding(), ECBBlockCipher(AESEngine()));
    cipher.init(
      true,
      PaddedBlockCipherParameters<CipherParameters, CipherParameters>(
        KeyParameter(Uint8List.fromList(key)),
        null,
      ),
    );
    return cipher.process(Uint8List.fromList(plain));
  }

  static Uint8List aesEcbDecrypt(List<int> key, List<int> cipherText) {
    final cipher = PaddedBlockCipherImpl(PKCS7Padding(), ECBBlockCipher(AESEngine()));
    cipher.init(
      false,
      PaddedBlockCipherParameters<CipherParameters, CipherParameters>(
        KeyParameter(Uint8List.fromList(key)),
        null,
      ),
    );
    return cipher.process(Uint8List.fromList(cipherText));
  }

  static Uint8List aesGcmEncrypt({
    required List<int> key,
    required List<int> nonce,
    required List<int> plain,
    List<int> aad = const [],
  }) {
    final gcm = GCMBlockCipher(AESEngine());
    gcm.init(
      true,
      AEADParameters(
        KeyParameter(Uint8List.fromList(key)),
        128,
        Uint8List.fromList(nonce),
        Uint8List.fromList(aad),
      ),
    );
    // process() 输出 = 密文 ‖ 16 字节 tag。
    return gcm.process(Uint8List.fromList(plain));
  }

  static Uint8List aesGcmDecrypt({
    required List<int> key,
    required List<int> nonce,
    required List<int> sealed,
    List<int> aad = const [],
  }) {
    final gcm = GCMBlockCipher(AESEngine());
    gcm.init(
      false,
      AEADParameters(
        KeyParameter(Uint8List.fromList(key)),
        128,
        Uint8List.fromList(nonce),
        Uint8List.fromList(aad),
      ),
    );
    return gcm.process(Uint8List.fromList(sealed));
  }

  // ── 签名 / 公钥 ──────────────────────────────────────────

  /// `xeapiSign(timestamp, nonce)` = `HMAC-SHA256(signKey, timestamp+nonce)` → base64。
  ///
  /// ⚠️ [signKey] 是**字符串**，不是 base64 密钥：api-enhanced 的
  /// `createHmac('sha256', xeapiSignKey)` 按 UTF-8 字节用（含结尾 `==`）。
  /// 实测（2026-11-29）当 base64 解码会得 `403 Invalid signature`。
  static String sign(String timestamp, String nonce) {
    final mac = Hmac(sha256, utf8.encode(signKey))
        .convert(utf8.encode('$timestamp$nonce'));
    return base64.encode(mac.bytes);
  }

  /// 解 `/api/bsr/sk/get` 的 `data.encryptedData`（base64）。
  static Map<String, dynamic> decryptPublicKey(String encryptedData) {
    final plain = aesEcbDecrypt(staticKey, base64.decode(encryptedData));
    return jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
  }

  // ── 请求体 ──────────────────────────────────────────────

  /// 复刻 api-enhanced `buildXeapiPlaintext` 的字段体积与顺序：
  /// `{"content":"...","queryString":"e_r=true"}`。
  static String buildPlaintext({
    required String uri,
    required Map<String, dynamic> data,
    String method = 'POST',
    String contentType = 'application/x-www-form-urlencoded;charset=utf-8',
  }) {
    final fields = <String, dynamic>{};
    final mediaType = contentType.split(';').first.toLowerCase();
    if (mediaType != 'application/x-www-form-urlencoded') {
      fields['contentType'] = contentType;
    }
    if (method.toUpperCase() != 'POST') fields['method'] = method.toUpperCase();

    final parsed = Uri.parse(uri);
    if (parsed.hasQuery) fields['queryString'] = parsed.query;

    final bodyData = Map<String, dynamic>.from(data)..remove('e_r');
    final body = bodyData.entries
        .map((e) => '${formEncode(e.key)}=${formEncode(_formValue(e.value))}')
        .join('&');
    if (body.isNotEmpty) {
      // api-enhanced 只对「非表单类型或非 UTF-8」走 base64 分支；本仓全部
      // 表单 UTF-8，故永远走 content。
      fields['content'] = body;
    }

    final existing = fields['queryString'] as String?;
    fields['queryString'] =
        existing == null || existing.isEmpty ? 'e_r=true' : '$existing&e_r=true';
    return jsonEncode(fields);
  }

  /// `URLSearchParams` 的值序列化口径。
  static String _formValue(Object? value) {
    if (value == null) return 'null';
    if (value is bool || value is num || value is String) return '$value';
    return value.toString();
  }

  /// `application/x-www-form-urlencoded`（`URLSearchParams.toString()` 口径）：
  /// 空格 → `+`，保留 `*-._` 与字母数字，其余按 UTF-8 字节百分号编码。
  static String formEncode(String input) {
    final sb = StringBuffer();
    for (final byte in utf8.encode(input)) {
      final c = String.fromCharCode(byte);
      final isAlnum =
          (byte >= 0x30 && byte <= 0x39) ||
          (byte >= 0x41 && byte <= 0x5a) ||
          (byte >= 0x61 && byte <= 0x7a);
      if (isAlnum || c == '*' || c == '-' || c == '.' || c == '_') {
        sb.write(c);
      } else if (c == ' ') {
        sb.write('+');
      } else {
        sb.write('%${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}');
      }
    }
    return sb.toString();
  }

  /// `xeapiMidTransform`：16 字节随机头 + 异或 + 旋转。
  static Uint8List midTransform(Uint8List cipherText, Uint8List random16) {
    final xored = Uint8List(cipherText.length);
    for (var i = 0; i < cipherText.length; i++) {
      xored[i] = cipherText[i] ^ random16[i & 0x0f];
    }
    final rot = xored.isEmpty ? 0 : (random16[0] & 0x0f) % xored.length;
    return Uint8List.fromList([
      ...random16,
      ...xored.sublist(rot),
      ...xored.sublist(0, rot),
    ]);
  }

  /// HKDF-SHA256：`Extract(zeros32, shared)` → `Expand(..., ephPub‖0x01)[0..16]`。
  static Uint8List deriveAesKey(Uint8List sharedSecret, Uint8List ephemeralPublic) {
    final prk = Hmac(sha256, Uint8List(32))
        .convert(sharedSecret.isEmpty ? Uint8List(32) : sharedSecret)
        .bytes;
    final okm = Hmac(sha256, prk).convert([...ephemeralPublic, 0x01]).bytes;
    return Uint8List.fromList(okm.sublist(0, 16));
  }

  /// `S` 段：X25519 → HKDF → AES-128-GCM(`"base64(dynamicKey)|os|sk"`)。
  static Uint8List encryptS({
    required Uint8List dynamicKey,
    required Map<String, dynamic> publicKeyState,
    required String os,
    Uint8List? ephemeralPrivate,
  }) {
    final peerRaw = base64.decode(publicKeyState['publicKey'] as String);
    final priv = ephemeralPrivate ?? randomBytes(32);
    final ephemeralPublic = X25519.scalarMultBase(priv);
    final shared = X25519.scalarMult(priv, peerRaw);
    final aesKey = deriveAesKey(shared, ephemeralPublic);
    final nonce = randomBytes(12);
    final plain = utf8.encode(
      '${base64.encode(dynamicKey)}|$os|${publicKeyState['sk'] ?? ''}',
    );
    final sealed = aesGcmEncrypt(key: aesKey, nonce: nonce, plain: plain);
    return Uint8List.fromList([...ephemeralPublic, ...nonce, ...sealed]);
  }

  /// 组 `C / S / R`。
  static Map<String, String> encrypt({
    required String uri,
    required Map<String, dynamic> data,
    required Map<String, dynamic> publicKeyState,
    Uint8List? sessionKey,
    String sessionId = '',
    String os = 'android',
  }) {
    final dynamicKey = sessionKey ?? randomBytes(16);
    final plaintext = utf8.encode(
      buildPlaintext(uri: uri, data: data),
    );
    final inner = aesEcbEncrypt(staticKey, plaintext);
    final transformed = midTransform(inner, randomBytes(16));
    final c = aesEcbEncrypt(dynamicKey, transformed);
    final s = encryptS(
      dynamicKey: dynamicKey,
      publicKeyState: publicKeyState,
      os: os,
    );
    final version = publicKeyState['version'] ?? '';
    final r = aesEcbEncrypt(
      staticKey,
      utf8.encode('$version|${sessionKey == null ? '' : sessionId}'),
    );
    return {
      'C': base64UrlNoPad(c),
      'S': base64.encode(s),
      'R': base64.encode(r),
    };
  }

  /// 游客 username（`module/register_anonimous.js`）：
  /// `base64(deviceId + ' ' + base64(md5(xor(deviceId, '3go8&$8*3*3h0k(2)2'))))`。
  ///
  /// ⚠️ 不能用 `NeteaseCrypto.anonymous`：那个是 **base64Url**（picUrl 同族），
  /// 这里服务端收的是**标准 base64**。
  static String anonymousUsername(String deviceId) {
    const xorKey = '3go8&\$8*3*3h0k(2)2';
    final bytes = utf8.encode(deviceId);
    final xored = Uint8List(bytes.length);
    for (var i = 0; i < bytes.length; i++) {
      xored[i] = (bytes[i] ^ xorKey.codeUnitAt(i % xorKey.length)) & 0xff;
    }
    final digest = md5.convert(xored).bytes;
    return base64.encode(utf8.encode('$deviceId ${base64.encode(digest)}'));
  }

  /// 响应解密：AES-ECB(eapiKey) →（可选）gunzip → JSON。
  static Map<String, dynamic> decryptResponse(List<int> body) {
    var plain = aesEcbDecrypt(eapiKeyBytes, body);
    if (plain.length > 2 && plain[0] == 0x1f && plain[1] == 0x8b) {
      plain = Uint8List.fromList(GZipCodec().decode(plain));
    }
    return jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
  }
}

/// RFC 7748 X25519（Montgomery ladder / BigInt）。
///
/// 非恒定时间：仅用于 xeapi 的每次握手（低频，且协商出的密钥不落盘），
/// 不用于 TLS 之类的长连接场景。
abstract final class X25519 {
  static final BigInt p = (BigInt.one << 255) - BigInt.from(19);
  static final BigInt _a24 = BigInt.from(121665);

  static final Uint8List basePoint = Uint8List(32)..[0] = 9;

  static Uint8List scalarMultBase(Uint8List scalar) =>
      scalarMult(scalar, basePoint);

  static Uint8List scalarMult(Uint8List scalar, Uint8List point) {
    final k = Uint8List.fromList(scalar);
    k[0] &= 248;
    k[31] &= 127;
    k[31] |= 64;

    final kBig = _leToBigInt(k);
    final u = _leToBigInt(point) & ((BigInt.one << 255) - BigInt.one);

    var x1 = u % p;
    var x2 = BigInt.one;
    var z2 = BigInt.zero;
    var x3 = u % p;
    var z3 = BigInt.one;
    var swap = 0;

    for (var t = 254; t >= 0; t--) {
      final kt = ((kBig >> t) & BigInt.one).toInt();
      swap ^= kt;
      if (swap == 1) {
        final tx = x2;
        x2 = x3;
        x3 = tx;
        final tz = z2;
        z2 = z3;
        z3 = tz;
      }
      swap = kt;

      final a = (x2 + z2) % p;
      final aa = (a * a) % p;
      final b = (x2 - z2) % p;
      final bb = (b * b) % p;
      final e = (aa - bb) % p;
      final c = (x3 + z3) % p;
      final d = (x3 - z3) % p;
      final da = (d * a) % p;
      final cb = (c * b) % p;
      x3 = ((da + cb) % p) * ((da + cb) % p) % p;
      z3 = x1 * (((da - cb) % p) * ((da - cb) % p) % p) % p;
      x2 = (aa * bb) % p;
      z2 = e * ((aa + _a24 * e) % p) % p;
    }
    if (swap == 1) {
      final tx = x2;
      x2 = x3;
      x3 = tx;
      final tz = z2;
      z2 = z3;
      z3 = tz;
    }
    final result = (x2 % p) * (z2.modPow(p - BigInt.two, p)) % p;
    return _bigIntToLe(result);
  }

  static BigInt _leToBigInt(Uint8List bytes) {
    var result = BigInt.zero;
    for (var i = bytes.length - 1; i >= 0; i--) {
      result = (result << 8) | BigInt.from(bytes[i]);
    }
    return result;
  }

  static Uint8List _bigIntToLe(BigInt value) {
    final out = Uint8List(32);
    var v = value;
    final mask = BigInt.from(0xff);
    for (var i = 0; i < 32; i++) {
      out[i] = (v & mask).toInt();
      v = v >> 8;
    }
    return out;
  }
}