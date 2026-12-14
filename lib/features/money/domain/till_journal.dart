// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4371 — France: a till's records are unalterable, chained and closed by
// period (art. 286 I 3° bis CGI). The server writes each entry once, as the
// canonical text `body`, and chains it to the previous entry of its stream:
//
//   hash = sha256("<position>|<previous_hash>|<kind>|<body>")
//
// The first entry of a stream chains on [tillJournalGenesis]. Anyone holding
// the entries checks the chain without a key, so this file is the verifier
// the app runs on an archive. The signature over each hash is the server's
// (a business key) and is checked there; here it is carried, never judged.
// Nothing here makes a till certified: it states the technical conditions.
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// The previous hash of the first entry of every stream.
const String tillJournalGenesis =
    '0000000000000000000000000000000000000000000000000000000000000000';

/// What a journal entry records. The wire word is [name] in snake case.
enum TillJournalKind {
  receipt('receipt'),
  correction('correction'),

  /// A till payment of an invoice: chained like every entry, never a sale.
  payment('payment'),
  duplicata('duplicata'),
  tillOpened('till_opened'),
  tillClosed('till_closed'),
  cashEntry('cash_entry'),
  parameterChanged('parameter_changed'),
  dayClose('day_close'),
  monthClose('month_close'),
  yearClose('year_close');

  const TillJournalKind(this.wire);

  final String wire;

  /// Null for a word this build does not know: the verifier names it.
  static TillJournalKind? fromWire(String wire) {
    for (final k in values) {
      if (k.wire == wire) return k;
    }
    return null;
  }

  bool get isClose =>
      this == TillJournalKind.dayClose ||
      this == TillJournalKind.monthClose ||
      this == TillJournalKind.yearClose;
}

/// One entry as the server stored it.
class TillJournalEntry {
  const TillJournalEntry({
    required this.stream,
    required this.position,
    required this.kind,
    required this.body,
    required this.previousHash,
    required this.hash,
    this.signature = '',
    this.signatureAlgo = 0,
    this.keyId = '',
    this.proof = false,
  });

  /// One line of an archive's `journal.jsonl`. A field of another type than the format's is a shape error.
  factory TillJournalEntry.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json, context: 'till_journal_entry');
    return TillJournalEntry(
      stream: r.stringOr('stream'),
      position: r.intOrNull('position') ?? 0,
      kind: r.stringOr('kind'),
      body: r.stringOr('body'),
      previousHash: r.stringOr('previous_hash'),
      hash: r.stringOr('hash'),
      signature: r.stringOr('signature'),
      signatureAlgo: r.intOrNull('signature_algo') ?? 0,
      keyId: r.stringOr('key_id'),
      proof: r.boolOr('proof', fallback: false),
    );
  }

  final String stream;
  final int position;

  /// The wire word; [TillJournalKind.fromWire] reads it.
  final String kind;

  /// The canonical text the server wrote and hashed, kept byte for byte.
  final String body;
  final String previousHash;
  final String hash;
  final String signature;
  final int signatureAlgo;

  /// The key that made [signature]; empty when unsigned or in an archive of the first format.
  final String keyId;

  /// An entry of the close's stream written after the period ended and before its close: it keeps the chain whole to
  /// the close and never counts in the period's amounts.
  final bool proof;

  Map<String, Object?> toJson() => {
    'stream': stream,
    'position': position,
    'kind': kind,
    'body': body,
    'previous_hash': previousHash,
    'hash': hash,
    'signature': signature,
    'signature_algo': signatureAlgo,
    'key_id': keyId,
    'proof': proof,
  };
}

/// The hash an entry must carry, computed from what it states.
String tillJournalHash({
  required int position,
  required String previousHash,
  required String kind,
  required String body,
}) => sha256
    .convert(utf8.encode('$position|$previousHash|$kind|$body'))
    .toString();

/// Why a journal does not verify, first finding first.
enum TillJournalFault {
  /// A stream does not start at position 1 on the genesis hash.
  badStart,

  /// A position is missing between two entries: one was removed.
  gap,

  /// Positions go backwards or repeat: entries were reordered or doubled.
  outOfOrder,

  /// An entry's hash is not the hash of what it states: it was changed.
  changed,

  /// An entry does not chain on the hash of the one before it.
  broken,

  /// An entry names a kind this build does not know.
  unknownKind,
}

class TillJournalFinding {
  const TillJournalFinding(this.fault, this.stream, this.position);

  final TillJournalFault fault;
  final String stream;
  final int position;

  @override
  String toString() => '${fault.name} at $stream#$position';
}

/// Checks every stream of [entries] in the order given (an archive's order).
/// [startsAt] gives, per stream, the position and hash the archive continues
/// from (an archive of a later period starts mid-chain); a stream not named
/// starts at 1 on [tillJournalGenesis]. An empty result is a verified journal.
List<TillJournalFinding> verifyTillJournal(
  List<TillJournalEntry> entries, {
  Map<String, ({int position, String hash})> startsAt = const {},
}) {
  final findings = <TillJournalFinding>[];
  final last = <String, ({int position, String hash})>{};
  for (final e in entries) {
    final prior =
        last[e.stream] ??
        startsAt[e.stream] ??
        (position: 0, hash: tillJournalGenesis);
    if (TillJournalKind.fromWire(e.kind) == null) {
      findings.add(
        TillJournalFinding(TillJournalFault.unknownKind, e.stream, e.position),
      );
    }
    if (e.position <= prior.position) {
      findings.add(
        TillJournalFinding(TillJournalFault.outOfOrder, e.stream, e.position),
      );
    } else if (e.position > prior.position + 1) {
      findings.add(
        TillJournalFinding(
          prior.position == 0 && !startsAt.containsKey(e.stream)
              ? TillJournalFault.badStart
              : TillJournalFault.gap,
          e.stream,
          e.position,
        ),
      );
    }
    final expected = tillJournalHash(
      position: e.position,
      previousHash: e.previousHash,
      kind: e.kind,
      body: e.body,
    );
    if (expected != e.hash) {
      findings.add(
        TillJournalFinding(TillJournalFault.changed, e.stream, e.position),
      );
    }
    if (e.previousHash != prior.hash) {
      findings.add(
        TillJournalFinding(TillJournalFault.broken, e.stream, e.position),
      );
    }
    if (e.position > prior.position) {
      last[e.stream] = (position: e.position, hash: e.hash);
    }
  }
  return findings;
}
