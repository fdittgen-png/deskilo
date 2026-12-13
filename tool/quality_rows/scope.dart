// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The scope of a quality run: `full`, or the shards (and the database) a
// queue run's change touches. One parser, read by the shard jobs (does this
// shard run?), the aggregate's plan (which shards may report
// `skippedByScope`), the classifier (may the database stand down?) and the
// scope calculator (tool/quality_scope.dart), so the word means one thing.
//
// The workflow computes the scope itself (its `scope` job) and passes `full`
// for every run that is not a dispatch on train/* or check/*; nothing a
// dispatcher types can narrow it. The gate shard (lint, tool, i18n) always
// runs: a scope that leaves it out still includes it.
import 'shard_of.dart';

/// The scope id of the database jobs (`quality · database` and its lifecycle).
const databaseScope = 'database';

/// Every shard id the default plan declares, in plan order.
const scopeShardIds = [
  gateShard,
  gate2Shard,
  moneyShard,
  reservationsShard,
  money2Shard,
  workspaceShard,
  restShard,
  coreShard,
];

/// Shards that run whatever the scope says.
const alwaysInScope = {gateShard};

class QualityScope {
  const QualityScope._(this.ids);

  /// The full run: every shard and the database.
  static const full = QualityScope._(null);

  /// The ids in scope, or null for the full run.
  final Set<String>? ids;

  bool get isFull => ids == null;

  /// Parses `full`, an empty value (the same) or a comma list of ids.
  /// Spaces around ids are ignored. An unknown id is a [FormatException]:
  /// a misspelt scope must never silently skip a shard.
  static QualityScope parse(String? raw) {
    final text = (raw ?? '').trim();
    if (text.isEmpty || text == 'full') return full;
    final known = {...scopeShardIds, databaseScope};
    final ids = <String>{...alwaysInScope};
    for (final part in text.split(',')) {
      final id = part.trim();
      if (id.isEmpty) continue;
      if (id == 'full') return full;
      if (!known.contains(id)) {
        throw FormatException(
          'the scope names "$id", which is no shard and not "$databaseScope" '
          '(known: ${[...scopeShardIds, databaseScope].join(', ')})',
        );
      }
      ids.add(id);
    }
    // Everything named is the full run.
    if (known.every(ids.contains)) return full;
    return QualityScope._(ids);
  }

  bool includes(String id) => ids == null || ids!.contains(id);

  /// The canonical spelling: `full`, or the ids in plan order.
  String get text => ids == null
      ? 'full'
      : [
          for (final id in [...scopeShardIds, databaseScope])
            if (ids!.contains(id)) id,
        ].join(',');
}
