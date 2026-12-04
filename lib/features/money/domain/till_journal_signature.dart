// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4371 — a journal entry's signature, checked with the business's public key
// alone, so an inspector holding an archive checks it without us. The signer
// (the `counter-journal-sign` edge function) signs the UTF-8 bytes of the
// entry's hash with ECDSA P-256 / SHA-256 and stores the signature as base64
// of r‖s (64 bytes, the WebCrypto form); the public key is base64 of the
// uncompressed point (65 bytes, WebCrypto's `raw` export).
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart' show visibleForTesting;
import 'package:pointycastle/export.dart';

import 'till_journal.dart';

/// `signature_algo` of an ECDSA P-256 / SHA-256 signature over the hash.
@visibleForTesting
const int tillJournalSignatureEcdsaP256 = 1;

/// What a signature check says about one entry.
enum TillJournalSignatureState {
  /// Signed with the key given, and the signature holds.
  valid,

  /// Not signed yet: the signer has not reached it.
  unsigned,

  /// Signed, and the signature does not hold for this hash and key.
  invalid,

  /// A signature formula this build does not check.
  unknownAlgo,
}

/// The public key's fingerprint, printed beside it: sha256 of its bytes, hex;
/// empty for a key that is not base64.
String tillJournalKeyFingerprint(String publicKeyBase64) {
  final bytes = _base64(publicKeyBase64);
  return bytes == null ? '' : sha256.convert(bytes).toString();
}

/// Checks [entry]'s signature against [publicKeyBase64]. A key or a signature
/// that cannot be read is [TillJournalSignatureState.invalid].
TillJournalSignatureState checkTillJournalSignature(
  TillJournalEntry entry,
  String publicKeyBase64,
) {
  if (entry.signature.isEmpty) return TillJournalSignatureState.unsigned;
  if (entry.signatureAlgo != tillJournalSignatureEcdsaP256) {
    return TillJournalSignatureState.unknownAlgo;
  }
  final params = ECCurve_secp256r1();
  final key = _publicKey(params, _base64(publicKeyBase64));
  final raw = _base64(entry.signature);
  if (key == null || raw == null || raw.length != 64) {
    return TillJournalSignatureState.invalid;
  }
  final signer = ECDSASigner(SHA256Digest())
    ..init(false, PublicKeyParameter<ECPublicKey>(key));
  final signature = ECSignature(
    _unsigned(raw.sublist(0, 32)),
    _unsigned(raw.sublist(32)),
  );
  return signer.verifySignature(
        Uint8List.fromList(utf8.encode(entry.hash)),
        signature,
      )
      ? TillJournalSignatureState.valid
      : TillJournalSignatureState.invalid;
}

final _base64Text = RegExp(
  r'^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$',
);

/// The bytes of standard base64 text, or null: checked first, so decoding never throws.
Uint8List? _base64(String text) =>
    text.isNotEmpty && _base64Text.hasMatch(text) ? base64.decode(text) : null;

/// P-256's field prime and curve constant b (FIPS 186-4, D.1.2.3); a = -3.
final _p = BigInt.parse(
  'ffffffff00000001000000000000000000000000ffffffffffffffffffffffff',
  radix: 16,
);
final _b = BigInt.parse(
  '5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b',
  radix: 16,
);

/// An uncompressed P-256 point (0x04, x, y) on the curve, or null.
ECPublicKey? _publicKey(ECDomainParameters params, Uint8List? bytes) {
  if (bytes == null || bytes.length != 65 || bytes[0] != 4) return null;
  final x = _unsigned(bytes.sublist(1, 33));
  final y = _unsigned(bytes.sublist(33));
  if (x >= _p || y >= _p) return null;
  final onCurve = (y * y - (x * x * x - BigInt.from(3) * x + _b)) % _p;
  if (onCurve != BigInt.zero) return null;
  return ECPublicKey(params.curve.createPoint(x, y), params);
}

BigInt _unsigned(List<int> bytes) =>
    bytes.fold(BigInt.zero, (n, b) => (n << 8) | BigInt.from(b));
