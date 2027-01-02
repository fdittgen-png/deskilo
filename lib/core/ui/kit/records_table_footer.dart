// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands around a records table's rows: the bar of actions on the
// selection, and the footer with the count, the filter that hides rows, the
// totals per currency with their scope, and beside them the sums of the
// columns that have one (what remains to pay), each under its column's name.
import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../l10n/context_l10n.dart';
import '../../theme/app_spacing.dart';
import '../adaptive/window_class.dart';
import 'records_table_model.dart';

/// The actions on the selection, each naming what it does to how many.
class RecordsBulkBar extends StatelessWidget {
  const RecordsBulkBar({
    required this.count,
    required this.actions,
    required this.keys,
    required this.onClear,
    super.key,
  });

  final int count;
  final List<RecordBulkAction> actions;
  final Set<String> keys;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Material(
      key: const ValueKey('records-bulk-bar'),
      color: theme.colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        child: Wrap(
          spacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(l10n.recordsSelected(count)),
            for (final a in actions)
              if (a.taken(keys) case final taken when taken.isNotEmpty)
                FilledButton.tonalIcon(
                  key: ValueKey('records-bulk-${a.id}'),
                  icon: Icon(a.icon),
                  label: Text(a.label(taken.length)),
                  onPressed: () => a.onRun(taken),
                ),
            TextButton(
              key: const ValueKey('records-clear-selection'),
              onPressed: onClear,
              child: Text(l10n.recordsClearSelection),
            ),
          ],
        ),
      ),
    );
  }
}

/// The footer: how many rows are shown and what hides the others, whether
/// everything is read, and the totals of [scope] per currency, each in its own currency.
class RecordsFooter extends StatelessWidget {
  const RecordsFooter({
    required this.shown,
    required this.loaded,
    required this.complete,
    this.counted = true,
    required this.totals,
    required this.scope,
    required this.format,
    this.filter = '',
    this.onShowAll,
    this.totalOf,
    this.sums = const [],
    this.dropped = 0,
    this.found,
    super.key,
  });

  /// What hides rows, in words (the typed text, the chip); empty when every
  /// row read is shown.
  final String filter;

  /// Takes the filter away; offered beside the words that name it.
  final VoidCallback? onShowAll;

  /// The name of the column the totals add up, when the table names one.
  final String? totalOf;

  /// The sums of single columns, over the same rows as [totals].
  final List<RecordSum> sums;
  final int shown;
  final int loaded;
  final bool complete;

  /// Whether the rows may be counted ([RecordsTable.counted]); otherwise the footer says that not everything is read, in
  /// the place of the count, of the totals and of the sums.
  final bool counted;
  final Map<String, int> totals;
  final TotalScope scope;
  final String Function(String currency, int minor) format;
  final int dropped;

  /// How many records a server found, of which [loaded] are here; null where every record is among the rows held.
  final int? found;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    List<Widget> amounts(Map<String, int> of, {required String key}) => [
      for (final c in [if (counted) ...of.keys]..sort())
        Text(
          format(c, of[c]!),
          key: ValueKey('$key-$c'),
          style: theme.textTheme.titleSmall,
        ),
    ];
    final total = amounts(totals, key: 'records-total');
    final uncounted = Text(
      l10n.recordsNotAllRead,
      key: const ValueKey('records-not-all-read'),
      style: muted,
    );
    return Padding(
      key: const ValueKey('records-footer'),
      // The button is a full touch target and takes the room of the padding
      // above and below the line, so a filter hides no row by making the
      // footer much taller. On a phone the parts wrap, and the last line keeps
      // its distance from the edge.
      padding: filter.isEmpty
          ? const EdgeInsets.all(AppSpacing.md)
          : EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              WindowClass.of(context) == WindowClass.compact
                  ? AppSpacing.md
                  : 0,
            ),
      child: Wrap(
        spacing: AppSpacing.lg,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (found case final found?)
            _served(context, found)
          else if (filter.isEmpty)
            if (counted)
              Text(l10n.recordsShown(shown), key: const ValueKey('records-count'))
            else
              uncounted
          else
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (counted)
                  Text(
                    l10n.recordsShownFiltered(shown, loaded, filter),
                    key: const ValueKey('records-count'),
                  )
                else
                  uncounted,
                _showAll(l10n),
              ],
            ),
          if (counted && !complete && found == null)
            Text(
              l10n.recordsPartlyRead(loaded),
              key: const ValueKey('records-partly-read'),
              style: muted,
            ),
          if (dropped > 0)
            Text(
              l10n.recordsDropped(dropped),
              key: const ValueKey('records-dropped'),
              style: muted,
            ),
          if (total.isNotEmpty && totalOf != null)
            Text(totalOf!, key: const ValueKey('records-total-of')),
          if (total.isNotEmpty)
            Text(
              _scopeWords(l10n),
              key: const ValueKey('records-total-scope'),
              style: muted,
            ),
          ...total,
          for (final sum in sums)
            if (amounts(sum.totals, key: 'records-sum-${sum.id}') case final each when each.isNotEmpty)
              // the name and its amounts stay together where the footer takes several lines
              Wrap(
                spacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [Text(sum.label, style: muted), ...each],
              ),
        ],
      ),
    );
  }

  /// Which records the totals are of.
  String _scopeWords(AppLocalizations l10n) => switch (scope) {
    TotalScope.selection => l10n.recordsTotalOfSelection,
    // a server adds up what it found, loaded or not
    _ when found != null && !complete => l10n.recordsTotalOfFound,
    _ => l10n.recordsTotalOfShown,
  };

  /// The way back from a filter to every record.
  Widget _showAll(AppLocalizations l10n) => TextButton(
    key: const ValueKey('records-show-all'),
    style: TextButton.styleFrom(
      minimumSize: const Size(48, 48),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    onPressed: onShowAll,
    child: Text(l10n.recordsShowAll),
  );

  /// What a server [found]: how many, how many of them are here while that is not all, and what they are filtered by.
  Widget _served(BuildContext context, int found) {
    final l10n = context.l10n;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          [
            if (complete) l10n.recordsShown(found) else l10n.recordsPartOf(loaded, found),
            if (filter.isNotEmpty) l10n.recordsFilteredBy(filter),
          ].join(' · '),
          key: const ValueKey('records-count'),
        ),
        if (filter.isNotEmpty) _showAll(l10n),
      ],
    );
  }
}
