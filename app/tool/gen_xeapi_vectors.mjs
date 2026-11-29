// 生成 xeapi 对齐向量（供 app/test/netease_xeapi_test.dart 使用）。
//
// 口径来源：api-enhanced `util/crypto.js` 的 xeapi 分支 / `util/xeapiKey.js`。
// 只用 node 内置 crypto，不依赖 api-enhanced 的 node_modules。
//
// 用法：node tool/gen_xeapi_vectors.mjs
import crypto from 'node:crypto'
import zlib from 'node:zlib'

const staticKey = Buffer.from(
  'ab1d5a430f6bb04a3f01e81ddd72bd916d5ce591248ac128714806d7f8fb1b84',
  'hex',
)
const signKey =
  'mUHCwVNWJbunMqAHf5MImuirT6plvs6VSFW62MGHstFQxhBGdEoIhLItH3djc4+FB/OKty3+lL2rGeoFBpVe5g=='
const eapiKey = Buffer.from('e82ckenh8dichen8')

const aesEcbEnc = (key, plain) => {
  const c = crypto.createCipheriv(`aes-${key.length * 8}-ecb`, key, Buffer.alloc(0))
  return Buffer.concat([c.update(plain), c.final()])
}

const sign = (ts, nonce) =>
  crypto
    .createHmac('sha256', signKey) // ← 字符串密钥（按 UTF-8），与 api-enhanced 一致
    .update(ts + nonce)
    .digest('base64')

const derive = (shared, eph) => {
  const prk = crypto
    .createHmac('sha256', Buffer.alloc(32))
    .update(shared.length ? shared : Buffer.alloc(32))
    .digest()
  return crypto
    .createHmac('sha256', prk)
    .update(Buffer.concat([eph, Buffer.from([1])]))
    .digest()
    .subarray(0, 16)
}

const hex = (b) => Buffer.from(b).toString('hex')
const b64 = (b) => Buffer.from(b).toString('base64')

const shared = Buffer.from(Array.from({ length: 32 }, (_, i) => i))
const eph = Buffer.from(Array.from({ length: 32 }, (_, i) => 255 - i))

const publicKeyState = {
  publicKey: Buffer.from(Array.from({ length: 32 }, (_, i) => i + 1)).toString(
    'base64',
  ),
  sk: 'deadbeefcafe',
  version: '2',
}

const respJson = JSON.stringify({ code: 200, data: { ok: true, n: 7 } })
const gz = zlib.gzipSync(Buffer.from(respJson))

const formSamples = [
  'x y+z/=',
  "!*'()~",
  '中文 key',
  'a&ampb',
]

const out = {
  sign: {
    timestamp: '1700000000000',
    nonce: '1234567890123456',
    expected: sign('1700000000000', '1234567890123456'),
  },
  deriveAesKey: {
    sharedHex: hex(shared),
    ephHex: hex(eph),
    expectedHex: hex(derive(shared, eph)),
  },
  publicKeyState: {
    json: JSON.stringify(publicKeyState),
    encryptedBase64: b64(
      aesEcbEnc(staticKey, Buffer.from(JSON.stringify(publicKeyState))),
    ),
  },
  response: {
    json: respJson,
    encryptedBase64: b64(aesEcbEnc(eapiKey, Buffer.from(respJson))),
  },
  responseGzip: {
    json: respJson,
    encryptedBase64: b64(aesEcbEnc(eapiKey, gz)),
  },
  formEncode: formSamples.map((s) => ({
    input: s,
    expected: new URLSearchParams({ k: s }).toString().slice(2),
  })),
}

console.log(JSON.stringify(out, null, 2))