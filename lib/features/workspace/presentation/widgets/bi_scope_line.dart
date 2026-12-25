// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a figure is narrowed to, in the words of the reader, and what its filters could not do: the line under a card of
// the analysis page and under a visual of a report.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_query.dart';
import '../../domain/kpi_sessions.dart';
import '../../providers/bi_class_names.dart';
import 'bi_session_views.dart' show sessionPartName;
import 'bi_toolbar.dart' show biDimensionName;

/// The names of the values [dimension] may be filtered by, as far as they are known: null for a dimension that is not one
/// of the classes. A service, a room or a teacher that is gone has no name here. Outside of a build ([watched] false) it
/// takes the names a widget watches at that moment.
Map<String, String>? biClassValueNames(
  WidgetRef ref,
  AppLocalizations l10n,
  String locale,
  String workspaceId,
  String dimension, {
  bool watched = true,
}) {
  final of = SessionKpiDimension.values.asNameMap()[dimension];
  if (of == null) return null;
  final names = biClassNamesProvider((workspaceId: workspaceId, of: of));
  String word(String key) => sessionPartName(of, key, l10n, locale)!;
  return switch (of) {
    SessionKpiDimension.weekday => {for (var d = 1; d <= DateTime.daysPerWeek; d++) '$d': word('$d')},
    SessionKpiDimension.hour => {for (var h = 0; h < Duration.hoursPerDay; h++) '$h': word('$h')},
    _ => {
      // empty-ok: a name not read is said as "as chosen in the report"
      ...?(watched ? ref.watch(names) : ref.read(names)).settled,
      if (of != SessionKpiDimension.service) SessionKpiQuery.noRoom: word(SessionKpiQuery.noRoom),
    },
  };
}

/// "Teacher: Ana" for [filter]; a value without a name is said as chosen in the report, never by its id. [watched] as in
/// [biClassValueNames].
String biFilterInWords(
  WidgetRef ref,
  AppLocalizations l10n,
  String locale,
  String workspaceId,
  BiFigureFilter filter, {
  bool watched = true,
}) {
  final names = biClassValueNames(ref, l10n, locale, workspaceId, filter.by, watched: watched);
  return l10n.labelWithValue(biDimensionName(l10n, filter.by), names?[filter.value] ?? l10n.biExportScopeUnnamed);
}

/// The line itself: [filter] in words, then whether filters were left out ([unapplied]) or have no one answer ([refused]).
/// Nothing when there is nothing to say.
class BiScopeLine extends ConsumerWidget {
  const BiScopeLine({
    super.key,
    required this.workspaceId,
    required this.id,
    this.filter,
    this.unapplied = false,
    this.refused = false,
  });

  final String workspaceId;

  /// The figure or the visual the line belongs to, for its keys.
  final String id;
  final BiFigureFilter? filter;
  final bool unapplied;
  final bool refused;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final small = Theme.of(context).textTheme.bodySmall;
    final locale = Localizations.localeOf(context).toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (filter case final f?)
          Text(
            biFilterInWords(ref, l10n, locale, workspaceId, f),
            key: ValueKey('bi-scope-$id'),
            style: small,
          ),
        if (refused) Text(l10n.biFilterOneAtATime, key: ValueKey('bi-scope-refused-$id')),
        if (unapplied) Text(l10n.biFilterNotReached, key: ValueKey('bi-scope-unapplied-$id'), style: small),
      ],
    );
  }
}
