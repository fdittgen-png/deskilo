// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4371 — a journal signature is checked with the business's public key alone.
// The vector below was made with WebCrypto (ECDSA P-256 / SHA-256, raw r‖s,
// raw public key), the form the signing edge function writes.
import 'package:deskilo/features/money/domain/till_journal.dart';
import 'package:deskilo/features/money/domain/till_journal_archive.dart';
import 'package:deskilo/features/money/domain/till_journal_signature.dart';
import 'package:flutter_test/flutter_test.dart';

const _publicKey =
    'BC3LUNTLpzOrGzdbLxfR6f4eGMDzPx8F+86jSAJfn4p6ZluKzoHbep1nkyMP+ySGpSRttF7Au0al4Jg4QFGjTiU=';
const _otherKey =
    'BI+ZbNt8Map/1uO64KHd/19Nywm6h7+D7hLWXh0wDe3L6ayWUPo+/Ln4nO7ZN2pMAGeTWk1IgYwYb4iX8TH9q3U=';
const _signature =
    'ldaky2XSwZjo6ukUBa2x1lN2/YKewBar95IdVnO7Ix/ZOwqhTzwyzERfNNwapSZpd1Mapiwt0bgzdKUvdMNdeA==';
final _hash = 'a' * 64;

TillJournalEntry entry({
  String? hash,
  String signature = _signature,
  int algo = tillJournalSignatureEcdsaP256,
}) => TillJournalEntry(
  stream: 'till:A',
  position: 1,
  kind: 'receipt',
  body: '{}',
  previousHash: tillJournalGenesis,
  hash: hash ?? _hash,
  signature: signature,
  signatureAlgo: algo,
);

void main() {
  test('a WebCrypto signature holds with its public key', () {
    expect(
      checkTillJournalSignature(entry(), _publicKey),
      TillJournalSignatureState.valid,
    );
  });

  test('another hash, another key or a flipped byte does not hold', () {
    expect(
      checkTillJournalSignature(entry(hash: 'b' * 64), _publicKey),
      TillJournalSignatureState.invalid,
    );
    expect(
      checkTillJournalSignature(entry(), _otherKey),
      TillJournalSignatureState.invalid,
    );
    final flipped = 'm${_signature.substring(1)}';
    expect(
      checkTillJournalSignature(entry(signature: flipped), _publicKey),
      TillJournalSignatureState.invalid,
    );
  });

  test('unsigned, unknown formula and unreadable input are named', () {
    expect(
      checkTillJournalSignature(entry(signature: ''), _publicKey),
      TillJournalSignatureState.unsigned,
    );
    expect(
      checkTillJournalSignature(entry(algo: 9), _publicKey),
      TillJournalSignatureState.unknownAlgo,
    );
    expect(
      checkTillJournalSignature(entry(signature: 'not base64!'), _publicKey),
      TillJournalSignatureState.invalid,
    );
    expect(
      checkTillJournalSignature(entry(), 'AAAA'),
      TillJournalSignatureState.invalid,
    );
  });

  test(
    'an archive with its key reports each signature and the key fingerprint',
    () {
      // The vector's hash is not a chain hash, so the chain finding is expected; the signature still holds.
      final bytes = buildTillJournalArchive(
        entries: [entry()],
        period: 'p',
        publicKey: _publicKey,
      );
      final check = verifyTillJournalArchive(bytes);
      expect(check.archiveFaults, isEmpty);
      expect(check.signatures, [TillJournalSignatureState.valid]);
      expect(check.signed, isTrue);
      expect(tillJournalKeyFingerprint(_publicKey), hasLength(64));
    },
  );

  test('an archive without a key checks no signature', () {
    final check = verifyTillJournalArchive(
      buildTillJournalArchive(entries: [entry()], period: 'p'),
    );
    expect(check.signatures, isEmpty);
    expect(check.signed, isFalse);
  });
}
