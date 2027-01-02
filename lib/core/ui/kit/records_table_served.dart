// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A records table whose rows a server holds: it finds, sorts, counts and adds up over all of them, and sends the rows a part at a
// time. The table hands out what the person asks for and shows what comes; the page reads it.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/context_l10n.dart';
import '../../theme/app_spacing.dart';
import 'records_table_model.dart';

/// What the server says of the records a table shows, and how it is asked for others.
@immutable
class RecordsServed {
  const RecordsServed({
    required this.onQuery,
    required this.matched,
    required this.counts,
    required this.totals,
    this.narrowed = false,
    this.asking = false,
    this.more,
  });

  /// Told what the person asks for: a chip and a column at once, a typed text when they stop typing.
  final ValueChanged<RecordsQuery> onQuery;

  /// How many records the question finds, those not loaded included.
  final int matched;

  /// How many records each chip holds, by its id.
  final Map<String, int> counts;

  /// What the records found come to, each currency for itself.
  final Map<String, int> totals;

  /// Whether the question that was answered leaves records out: no row is then not the same as no record.
  final bool narrowed;

  /// Whether the next answer is under way: the rows shown are still those of the one before.
  final bool asking;

  /// The records found and not loaded; null when all are.
  final RecordsMore? more;
}

/// The next part of the records, on the server.
@immutable
class RecordsMore {
  const RecordsMore({required this.onMore, this.reading = false, this.failed = false});

  final VoidCallback onMore;
  final bool reading;

  /// Whether it could not be read: it is then asked for again by the person alone.
  final bool failed;
}

/// Hands a changed query out: a typed text after a pause, anything else at once.
class RecordsAsking {
  RecordsAsking(this._asked, this._ask);

  /// How long a person stops typing before the server is asked.
  static const pause = Duration(milliseconds: 300);

  RecordsQuery _asked;
  final ValueChanged<RecordsQuery> _ask;
  Timer? _typing;

  /// Told each [query] of the table.
  void changed(RecordsQuery query) {
    final before = _asked;
    if (query.chip != before.chip || query.sortColumn != before.sortColumn || query.ascending != before.ascending) {
      _hand(query);
    } else if (query.text.trim() != before.text.trim()) {
      _typing?.cancel();
      _typing = Timer(pause, () => _hand(query));
    } else {
      // typed and taken back before anything was asked
      _typing?.cancel();
    }
  }

  void _hand(RecordsQuery query) {
    _typing?.cancel();
    _asked = query;
    _ask(query);
  }

  /// Asks nothing any more.
  void dispose() => _typing?.cancel();
}

/// What stands under the last row of a served table: the next part, or that the question finds nothing.
class RecordsEnd extends StatelessWidget {
  const RecordsEnd({required this.served, required this.none, super.key});

  final RecordsServed served;

  /// Whether no row stands above.
  final bool none;

  /// How near the end of the rows the next part is read.
  static const _near = 600.0;

  /// [rows], the scroll that holds this end: the next part is asked for when the person comes near it.
  Widget watching(Widget rows) => NotificationListener<Notification>(
    onNotification: (n) {
      final metrics = switch (n) {
        ScrollMetricsNotification(depth: 0, :final metrics) => metrics,
        ScrollUpdateNotification(depth: 0, :final metrics) => metrics,
        _ => null,
      };
      final more = served.more;
      if (metrics != null && metrics.axis == Axis.vertical && metrics.extentAfter < _near) {
        if (more != null && !more.reading && !more.failed && !served.asking) more.onMore();
      }
      return false;
    },
    child: rows,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final quiet = Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final more = served.more;
    final child = switch (more) {
      null when none && !served.asking => Text(l10n.recordsNoneFound, key: const ValueKey('records-none-found'), style: quiet),
      null => null,
      RecordsMore(reading: true) => const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2)),
      RecordsMore(:final failed, :final onMore) => Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        children: [
          if (failed) Text(l10n.recordsMoreFailed, key: const ValueKey('records-more-failed'), style: quiet),
          TextButton(
            key: const ValueKey('records-more'),
            onPressed: onMore,
            child: Text(failed ? l10n.commonRetry : l10n.recordsMore),
          ),
        ],
      ),
    };
    if (child == null) return const SizedBox.shrink();
    return Padding(padding: const EdgeInsets.all(AppSpacing.md), child: Center(child: child));
  }
}
