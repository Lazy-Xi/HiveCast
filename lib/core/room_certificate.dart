import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:pointycastle/export.dart';

// Generate in a short-lived isolate so signing state and intermediate key
// material are never retained by the room. Only the TLS context outlives setup.
Future<(SecurityContext, String)> roomContext(String ip) async {
  final (certificate, key, pin) = await Isolate.run(() => _issue(ip));
  try {
    final context = SecurityContext()
      ..useCertificateChainBytes(certificate)
      ..usePrivateKeyBytes(key);
    return (context, pin);
  } finally {
    key.fillRange(0, key.length, 0);
  }
}

(Uint8List, Uint8List, String) _issue(String ip) {
  final random = Random.secure();
  final rng = FortunaRandom()
    ..seed(
      KeyParameter(
        Uint8List.fromList(List.generate(32, (_) => random.nextInt(256))),
      ),
    );
  final curve = ECCurve_secp256r1();
  final generator = ECKeyGenerator()
    ..init(ParametersWithRandom(ECKeyGeneratorParameters(curve), rng));
  final pair = generator.generateKeyPair();
  final private = pair.privateKey;
  final public = pair.publicKey.Q!.getEncoded(false);
  final algorithm = _seq([
    0x06,
    8,
    42,
    134,
    72,
    206,
    61,
    4,
    3,
    2,
  ]); // ecdsa-with-SHA256
  final ec = _seq([
    6, 7, 42, 134, 72, 206, 61, 2, 1, // id-ecPublicKey
    6, 8, 42, 134, 72, 206, 61, 3, 1, 7, // prime256v1
  ]);
  final name = _seq(
    _der(49, _seq([6, 3, 85, 4, 3, ..._der(12, utf8.encode(ip))])),
  );
  final now = DateTime.now().toUtc();
  final san = _seq(_der(0x87, InternetAddress(ip).rawAddress));
  final tbs = _seq([
    0xa0, 3, 2, 1, 2, // X.509 v3
    ..._integer(rng.nextBigInteger(128) | BigInt.one),
    ...algorithm, ...name,
    ..._seq([
      ..._time(now.subtract(const Duration(minutes: 5))),
      ..._time(now.add(const Duration(days: 1))),
    ]),
    ...name,
    ..._seq([
      ...ec,
      ..._der(3, [0, ...public]),
    ]),
    ..._der(
      0xa3,
      _seq([
        ..._extension(17, san),
        ..._extension(19, _seq([]), critical: true), // CA=false
        ..._extension(15, [3, 2, 7, 128], critical: true), // digitalSignature
        ..._extension(37, _seq([6, 8, 43, 6, 1, 5, 5, 7, 3, 1])), // serverAuth
      ]),
    ),
  ]);
  final signer = ECDSASigner(SHA256Digest(), HMac(SHA256Digest(), 64))
    ..init(true, PrivateKeyParameter<ECPrivateKey>(private));
  final signature = signer.generateSignature(tbs) as ECSignature;
  final sig = _seq([..._integer(signature.r), ..._integer(signature.s)]);
  final cert = _seq([
    ...tbs,
    ...algorithm,
    ..._der(3, [0, ...sig]),
  ]);
  final scalar = _bytes(private.d!, 32);
  final key = _seq([
    2,
    1,
    0,
    ...ec,
    ..._der(4, _seq([2, 1, 1, ..._der(4, scalar)])),
  ]);
  return (
    _pem('CERTIFICATE', cert),
    _pem('PRIVATE KEY', key),
    crypto.sha256.convert(cert).toString(),
  );
}

Uint8List _pem(String label, List<int> bytes) => ascii.encode(
  '-----BEGIN $label-----\n${base64.encode(bytes)}\n-----END $label-----\n',
);

Uint8List _seq(List<int> value) => _der(48, value);
Uint8List _der(int tag, List<int> value) {
  final n = value.length;
  if (n > 65535) throw const FormatException('DER length');
  return Uint8List.fromList([
    tag,
    if (n < 128) n else if (n < 256) ...[129, n] else ...[130, n >> 8, n & 255],
    ...value,
  ]);
}

List<int> _bytes(BigInt value, int length) => List.generate(
  length,
  (i) => (value >> ((length - i - 1) * 8)).toUnsigned(8).toInt(),
);
Uint8List _integer(BigInt n) => _der(2, _bytes(n, n.bitLength ~/ 8 + 1));
Uint8List _time(DateTime date) {
  final digits = date
      .toIso8601String()
      .split('.')
      .first
      .replaceAll(RegExp('[^0-9]'), '');
  return date.year < 2050
      ? _der(23, ascii.encode('${digits.substring(2)}Z'))
      : _der(24, ascii.encode('${digits}Z'));
}

Uint8List _extension(int id, List<int> value, {bool critical = false}) => _seq([
  6,
  3,
  85,
  4,
  id,
  if (critical) ...[1, 1, 255],
  ..._der(4, value),
]);
