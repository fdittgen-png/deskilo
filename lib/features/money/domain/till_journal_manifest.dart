// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a closed period's archive states beside its entries, as the server's close froze it (#4928, #4930): per stream
// the last entry before the period and the last entry of it, the close the archive ends with, and every public key of
// the business with its rank. The same shapes are read from the server's answer and from an archive's manifest.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// A point of a stream: a position and the hash of the entry there (position 0 on the genesis hash: before the first).
typedef TillJournalPoint = ({int position, String hash});

TillJournalPoint _point(Object? raw, String context) {
  final r = JsonReader.of(raw, context: context);
  return (position: r.integer('position'), hash: r.string('hash'));
}

Map<String, Object?> _pointJson(TillJournalPoint p) => {
  'position': p.position,
  'hash': p.hash,
};

/// A stream's part of a period: after [start], up to and including [end].
class TillJournalBounds {
  const TillJournalBounds({required this.start, required this.end});

  factory TillJournalBounds.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'till_journal_bounds');
    return TillJournalBounds(
      start: _point(r.raw('start'), 'till_journal_bounds.start'),
      end: _point(r.raw('end'), 'till_journal_bounds.end'),
    );
  }

  final TillJournalPoint start;
  final TillJournalPoint end;

  /// How many entries of the stream the period holds.
  int get count => end.position - start.position;

  Map<String, Object?> toJson() => {
    'start': _pointJson(start),
    'end': _pointJson(end),
  };

  @override
  bool operator ==(Object other) =>
      other is TillJournalBounds && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

/// Each stream's bounds, read from a JSON object keyed by stream.
Map<String, TillJournalBounds> tillJournalBoundsOf(Map<String, Object?> json) =>
    {
      for (final MapEntry(:key, :value) in json.entries)
        key: TillJournalBounds.fromJson(value),
    };

/// The close an archive ends with: where it is in its stream and its hash.
class TillJournalCloseRef {
  const TillJournalCloseRef({
    required this.stream,
    required this.position,
    required this.hash,
  });

  static TillJournalCloseRef? fromJson(Object? raw) {
    if (raw == null) return null;
    final r = JsonReader.of(raw, context: 'till_journal_close');
    return TillJournalCloseRef(
      stream: r.string('stream'),
      position: r.integer('position'),
      hash: r.string('hash'),
    );
  }

  final String stream;
  final int position;
  final String hash;

  Map<String, Object?> toJson() => {
    'stream': stream,
    'position': position,
    'hash': hash,
  };
}

/// A public key of the business: its id, its rank (1 the first), its fingerprint and when it served.
class TillJournalKey {
  const TillJournalKey({
    required this.id,
    required this.version,
    required this.publicKey,
    required this.fingerprint,
    this.createdAt = '',
    this.retiredAt = '',
  });

  factory TillJournalKey.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'till_journal_key');
    return TillJournalKey(
      id: r.string('key_id'),
      version: r.integer('version'),
      publicKey: r.string('public_key'),
      fingerprint: r.string('fingerprint'),
      createdAt: r.stringOr('created_at'),
      retiredAt: r.stringOr('retired_at'),
    );
  }

  final String id;
  final int version;
  final String publicKey;
  final String fingerprint;
  final String createdAt;

  /// Empty while the key signs.
  final String retiredAt;

  Map<String, Object?> toJson() => {
    'key_id': id,
    'version': version,
    'public_key': publicKey,
    'fingerprint': fingerprint,
    'created_at': createdAt,
    'retired_at': retiredAt,
  };
}

/// What a close states about its archive beside the entries: the close itself, the bounds it froze, whether it
/// states them, its kind, and every public key of the business.
class TillJournalCloseFacts {
  const TillJournalCloseFacts({
    this.close,
    this.streams = const {},
    this.statesBounds = false,
    this.kind = '',
    this.keys = const [],
  });

  final TillJournalCloseRef? close;
  final Map<String, TillJournalBounds> streams;
  final bool statesBounds;

  /// `month_close` or `year_close`; empty in an archive of the first format.
  final String kind;
  final List<TillJournalKey> keys;
}
