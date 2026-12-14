// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4928 #4930 #5017 -- a closed period's archive is judged twice, apart: whether it holds together, and whether it is
// fiscal evidence. The fixture is pgTAP 786's April: a close made after a business entry was written past the period's
// end (a delayed close), so the business stream reaches the close through a proof-only entry; a till payment of an
// invoice in the period is chained and is no revenue. Genuine, it verifies and is evidence, read back from its bytes
// alone with the business's key pinned (as outside the source business). After a key replacement each entry is checked
// with its own key. An archive whose close waits for its signature, signed with a key the reader does not trust or the
// archive does not carry, damaged, missing an entry, whose manifest claims another period or bounds, or whose close
// states other totals is no evidence and says why; a close sealed before closes stated their bounds still verifies and
// says it states none. An archive of the first format is still read.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:deskilo/features/money/domain/till_journal.dart';
import 'package:deskilo/features/money/domain/till_journal_archive.dart';
import 'package:deskilo/features/money/domain/till_journal_evidence.dart';
import 'package:deskilo/features/money/domain/till_journal_manifest.dart';
import 'package:deskilo/features/money/domain/till_journal_notice.dart';
import 'package:deskilo/features/money/domain/till_journal_period.dart';
import 'package:deskilo/features/money/domain/till_journal_signature.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/export.dart';

/// A signing key of the test business: a fixed scalar, its public point and its listing.
class _Key {
  _Key(this.id, this.version, String scalarHex)
    : scalar = BigInt.parse(scalarHex, radix: 16);

  final String id;
  final int version;
  final BigInt scalar;

  String get publicKey =>
      base64.encode((ECCurve_secp256r1().G * scalar)!.getEncoded(false));

  TillJournalKey get listed => TillJournalKey(
    id: id,
    version: version,
    publicKey: publicKey,
    fingerprint: tillJournalKeyFingerprint(publicKey),
  );

  String sign(String hash) {
    final params = ECCurve_secp256r1();
    final random = FortunaRandom()
      ..seed(
        KeyParameter(Uint8List.fromList(utf8.encode(hash.substring(0, 32)))),
      );
    final signer = ECDSASigner(SHA256Digest())
      ..init(
        true,
        ParametersWithRandom(
          PrivateKeyParameter<ECPrivateKey>(ECPrivateKey(scalar, params)),
          random,
        ),
      );
    final s = signer.generateSignature(
      Uint8List.fromList(utf8.encode(hash)),
    ) as ECSignature;
    List<int> b32(BigInt n) => List<int>.generate(
      32,
      (i) => ((n >> (8 * (31 - i))) & BigInt.from(0xff)).toInt(),
    );
    return base64.encode([...b32(s.r), ...b32(s.s)]);
  }
}

final _k1 = _Key(
  'k1',
  1,
  '1c0d1f2e3a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5',
);
final _k2 = _Key(
  'k2',
  2,
  '2d0e1f2e3a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e6',
);

/// A stream written as the server chains it; each entry signed by the key [signer] names for its position.
class _Stream {
  _Stream(this.name);

  final String name;
  final List<TillJournalEntry> entries = [];

  TillJournalEntry add(
    String kind,
    Object body, {
    _Key? signer,
    bool sign = true,
  }) {
    final position = entries.length + 1;
    final previous = entries.isEmpty ? tillJournalGenesis : entries.last.hash;
    final text = body is String ? body : jsonEncode(body);
    final hash = tillJournalHash(
      position: position,
      previousHash: previous,
      kind: kind,
      body: text,
    );
    final key = signer ?? _k1;
    final e = TillJournalEntry(
      stream: name,
      position: position,
      kind: kind,
      body: text,
      previousHash: previous,
      hash: hash,
      signature: sign ? key.sign(hash) : '',
      signatureAlgo: sign ? tillJournalSignatureEcdsaP256 : 0,
      keyId: sign ? key.id : '',
    );
    entries.add(e);
    return e;
  }

  TillJournalPoint at(int position) => (
    position: position,
    hash: position == 0 ? tillJournalGenesis : entries[position - 1].hash,
  );
}

TillJournalEntry _asProof(TillJournalEntry e, {bool proof = true}) =>
    TillJournalEntry(
      stream: e.stream,
      position: e.position,
      kind: e.kind,
      body: e.body,
      previousHash: e.previousHash,
      hash: e.hash,
      signature: e.signature,
      signatureAlgo: e.signatureAlgo,
      keyId: e.keyId,
      proof: proof,
    );

/// pgTAP 786's April: March before it, April's sales (a payment among them), a business entry past its end, its close.
({TillJournalArchiveData data, Uint8List bytes}) _april({
  bool closeSigned = true,
  _Key? lateSigner,
  List<Map<String, Object?>>? statedTotals,
  bool statesBounds = true,
  String manifestPeriod = '2025-04',
  bool markProof = true,
  List<TillJournalKey>? keys,
}) {
  final till = _Stream('till:A');
  final business = _Stream('business');
  // the streams interleave in time; each is its own chain
  till
    ..add('till_opened', {})
    ..add('receipt', {'currency': 'EUR', 'total_minor': 200})
    ..add('receipt', {'currency': 'EUR', 'total_minor': 1000})
    ..add('receipt', {
      'currency': 'EUR',
      'total_minor': 500,
    }, signer: lateSigner)
    ..add('payment', {
      'currency': 'EUR',
      'total_minor': 1200,
      'kind': 'payment',
    }, signer: lateSigner)
    ..add('receipt', {
      'currency': 'USD',
      'total_minor': 900,
    }, signer: lateSigner)
    // after April ended
    ..add('receipt', {
      'currency': 'EUR',
      'total_minor': 300,
    }, signer: lateSigner);
  business
    ..add('day_close', {'business_date': '2025-03-31'})
    ..add('day_close', {'business_date': '2025-04-30'}, signer: lateSigner)
    // written after April ended and before its close
    ..add('parameter_changed', {
      'setting': 'counter.blind_count',
    }, signer: lateSigner);
  final streams = {
    'till:A': TillJournalBounds(start: till.at(2), end: till.at(6)),
    'business': TillJournalBounds(start: business.at(1), end: business.at(2)),
  };
  final close = business.add(
    'month_close',
    {
      'period': '2025-04',
      'from': '2025-04-01',
      'to': '2025-05-01',
      'period_totals':
          statedTotals ??
          [
            {
              'currency': 'EUR',
              'sales_minor': 1500,
              'corrections_minor': 0,
              'receipts': 2,
            },
            {
              'currency': 'USD',
              'sales_minor': 900,
              'corrections_minor': 0,
              'receipts': 1,
            },
          ],
      if (statesBounds)
        'streams': {
          for (final MapEntry(:key, :value) in streams.entries)
            key: value.toJson(),
        },
    },
    signer: lateSigner,
    sign: closeSigned,
  );
  final entries = [
    business.entries[1],
    _asProof(business.entries[2], proof: markProof),
    close,
    ...till.entries.sublist(2, 6),
  ];
  final data = TillJournalArchiveData(
    period: manifestPeriod,
    entries: entries,
    startsAt: {'till:A': till.at(2), 'business': business.at(1)},
    publicKey: (lateSigner ?? _k1).publicKey,
    keys: keys ?? [_k1.listed, if (lateSigner != null) lateSigner.listed],
    close: TillJournalCloseRef(
      stream: 'business',
      position: close.position,
      hash: close.hash,
    ),
    streams: streams,
    statesBounds: statesBounds,
    kind: 'month_close',
  );
  return (data: data, bytes: data.toBytes());
}

Set<TillJournalEvidenceFault> _faults(TillJournalArchiveCheck c) =>
    c.evidence.faults.toSet();

void main() {
  test('the genuine delayed close verifies and is evidence, read back from its bytes alone with the key pinned', () {
    final check = verifyTillJournalArchive(
      _april().bytes,
      trustedFingerprints: {_k1.listed.fingerprint},
    );
    expect(
      check.verified,
      isTrue,
      reason: '${check.archiveFaults} ${check.findings}',
    );
    expect(check.signed, isTrue);
    expect(check.evidence.holds, isTrue, reason: '${check.evidence.faults}');
    expect(
      check.entries
          .where((e) => e.proof)
          .map((e) => '${e.stream}#${e.position}'),
      ['business#3'],
    );
  });

  test(
    'the archive carries the French reader notice, versioned in its manifest',
    () {
      final zip = ZipDecoder().decodeBytes(_april().bytes);
      expect(
        utf8.decode(zip.findFile(tillJournalNoticeFile)!.content),
        tillJournalNoticeText,
      );
      final manifest = jsonDecode(
        utf8.decode(zip.findFile(tillJournalArchiveManifest)!.content),
      ) as Map;
      expect(
        (manifest['format'], manifest['notice_version'], manifest['notice']),
        (2, tillJournalNoticeVersion, tillJournalNoticeFile),
      );
    },
  );

  test('the same answer is the same bytes', () {
    expect(_april().bytes, _april().bytes);
  });

  test(
    'after a key replacement each entry is checked with the key that signed it',
    () {
      final check = verifyTillJournalArchive(
        _april(lateSigner: _k2).bytes,
        trustedFingerprints: {_k1.listed.fingerprint, _k2.listed.fingerprint},
      );
      expect(check.evidence.holds, isTrue, reason: '${check.evidence.faults}');
      expect({for (final e in check.entries) e.keyId}, {'k1', 'k2'});
    },
  );

  test('a close waiting for its signature is no evidence yet, while the archive holds together', () {
    final check = verifyTillJournalArchive(_april(closeSigned: false).bytes);
    expect(check.verified, isTrue);
    expect(_faults(check), {TillJournalEvidenceFault.closeUnsigned});
  });

  test('a key the reader does not trust, or one the archive does not carry, is no evidence', () {
    expect(
      _faults(
        verifyTillJournalArchive(
          _april().bytes,
          trustedFingerprints: {'f' * 64},
        ),
      ),
      {TillJournalEvidenceFault.untrustedKey},
    );
    expect(
      _faults(
        verifyTillJournalArchive(
          _april(lateSigner: _k2, keys: [_k1.listed]).bytes,
        ),
      ),
      {TillJournalEvidenceFault.unknownKey},
    );
  });

  test('a changed entry is a structural fault and no evidence', () {
    final good = _april().data;
    TillJournalEntry forge(TillJournalEntry e) => TillJournalEntry(
      stream: e.stream,
      position: e.position,
      kind: e.kind,
      body: e.body.replaceFirst('1000', '100'),
      previousHash: e.previousHash,
      hash: e.hash,
      signature: e.signature,
      signatureAlgo: e.signatureAlgo,
      keyId: e.keyId,
    );
    final forged = good.entries
        .map((e) => e.body.contains('"total_minor":1000') ? forge(e) : e)
        .toList();
    final check = verifyTillJournalArchive(_rebuilt(good, forged));
    expect(check.verified, isFalse);
    expect(_faults(check), contains(TillJournalEvidenceFault.structure));
  });

  test('a missing entry is no evidence: the chain has a gap and the close counts more', () {
    final good = _april().data;
    final check = verifyTillJournalArchive(
      _rebuilt(good, [...good.entries.take(4), ...good.entries.skip(5)]),
    );
    expect(check.verified, isFalse);
    expect(
      _faults(check),
      containsAll([
        TillJournalEvidenceFault.structure,
        TillJournalEvidenceFault.countMismatch,
      ]),
    );
  });

  test(
    "a manifest claiming another period than its close's is no evidence",
    () {
      expect(
        _faults(
          verifyTillJournalArchive(_april(manifestPeriod: '2025-05').bytes),
        ),
        {TillJournalEvidenceFault.periodMismatch},
      );
    },
  );

  test('a proof-only entry not marked so is no evidence', () {
    expect(_faults(verifyTillJournalArchive(_april(markProof: false).bytes)), {
      TillJournalEvidenceFault.boundsMismatch,
    });
  });

  test('a close stating other totals than its entries sum to is no evidence: a payment is never revenue', () {
    final withPayment = [
      {
        'currency': 'EUR',
        'sales_minor': 2700,
        'corrections_minor': 0,
        'receipts': 3,
      },
      {
        'currency': 'USD',
        'sales_minor': 900,
        'corrections_minor': 0,
        'receipts': 1,
      },
    ];
    expect(
      _faults(
        verifyTillJournalArchive(_april(statedTotals: withPayment).bytes),
      ),
      {TillJournalEvidenceFault.totalsMismatch},
    );
  });

  test('a close sealed before closes stated their bounds still verifies, and says it states none', () {
    final check = verifyTillJournalArchive(_april(statesBounds: false).bytes);
    expect(check.verified, isTrue);
    expect(_faults(check), {TillJournalEvidenceFault.boundsNotStated});
  });

  test('an archive of the first format is still read: one key, no close', () {
    final till = _Stream('till:A')
      ..add('receipt', {'currency': 'EUR', 'total_minor': 100});
    final bytes = _formatOne(till.entries, _k1.publicKey);
    final check = verifyTillJournalArchive(bytes);
    expect(check.verified, isTrue);
    expect(check.signed, isTrue);
    expect(_faults(check), {TillJournalEvidenceFault.noClose});
  });

  test("the server's archive answer is read whole: keys, close, bounds", () {
    final data = _april(lateSigner: _k2).data;
    final answer = {
      'format': 2,
      'period': data.period,
      'kind': data.kind,
      'public_key': data.publicKey,
      'keys': [for (final k in data.keys) k.toJson()],
      'close': data.close!.toJson(),
      'streams': {
        for (final MapEntry(:key, :value) in data.streams.entries)
          key: value.toJson(),
      },
      'states_bounds': true,
      'starts_at': {
        for (final MapEntry(:key, :value) in data.startsAt.entries)
          key: {'position': value.position, 'hash': value.hash},
      },
      'entries': [for (final e in data.entries) e.toJson()],
    };
    final read = TillJournalArchiveData.fromAnswer(
      jsonDecode(jsonEncode(answer)),
    );
    expect(read.toBytes(), data.toBytes());
  });

  test('the last fiscal year is named by the year it starts in', () {
    expect(TillPeriodKind.year.periodBefore(DateTime(2026, 12, 14)), '2025');
    expect(
      TillPeriodKind.year.periodBefore(
        DateTime(2026, 12, 14),
        fiscalStartMonth: 7,
      ),
      '2025',
    );
    expect(
      TillPeriodKind.year.periodBefore(
        DateTime(2026, 3, 14),
        fiscalStartMonth: 7,
      ),
      '2024',
    );
  });

  test('a payment is a kind of its own', () {
    expect(TillJournalKind.fromWire('payment'), TillJournalKind.payment);
  });
}

/// The archive of [data] with its entries replaced, the manifest rebuilt over them (as a forger would).
Uint8List _rebuilt(
  TillJournalArchiveData data,
  List<TillJournalEntry> entries,
) => buildTillJournalArchive(
  entries: entries,
  period: data.period,
  startsAt: data.startsAt,
  publicKey: data.publicKey,
  facts: TillJournalCloseFacts(
    keys: data.keys,
    close: data.close,
    streams: data.streams,
    statesBounds: data.statesBounds,
    kind: data.kind,
  ),
);

/// An archive as the first format wrote it: one key in the manifest, entries without key ids.
List<int> _formatOne(List<TillJournalEntry> entries, String publicKey) {
  final lines = [
    for (final e in entries)
      '${jsonEncode(e.toJson()
        ..remove('key_id')
        ..remove('proof'))}\n',
  ].join();
  final journal = utf8.encode(lines);
  final manifest = utf8.encode(
    jsonEncode({
      'format': 1,
      'period': '2026-11',
      'entries': entries.length,
      'journal_sha256': sha256Hex(journal),
      'signature': '',
      'signature_algo': 0,
      'public_key': publicKey,
      'public_key_sha256': tillJournalKeyFingerprint(publicKey),
      'starts_at': <String, Object?>{},
    }),
  );
  final archive = Archive()
    ..addFile(
      ArchiveFile(tillJournalArchiveManifest, manifest.length, manifest),
    )
    ..addFile(ArchiveFile(tillJournalArchiveJournal, journal.length, journal));
  return ZipEncoder().encode(archive);
}

String sha256Hex(List<int> bytes) => SHA256Digest()
    .process(Uint8List.fromList(bytes))
    .map((b) => b.toRadixString(16).padLeft(2, '0'))
    .join();
