// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3626 (desk M7) — the rows both places-down grids share: which rows the
// places make (with a header where the level changes), the place's name cell
// and the row itself.
import 'package:flutter/material.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_spacing.dart';
import '../../features/reservations/presentation/widgets/resource_row_info.dart' show deskKindWords;
import '../../l10n/app_localizations.dart';
import 'desk_calendar.dart';
import 'desk_metrics.dart';

/// One line of a places-down grid: a level's header or a place.
class DeskGridEntry {
  const DeskGridEntry.header(String this.header) : place = null;
  const DeskGridEntry.place(DeskPlace this.place) : header = null;

  final String? header;
  final DeskPlace? place;

  double get height => place == null
      ? DeskCalendarMetrics.levelHeader
      : DeskCalendarMetrics.rowHeight;
}

/// The entries of [rows]: with more than one level among them each group
/// starts with its level's name from [levelNames] (`levelLabels`, so two
/// levels of one name are told apart). #4847 -- a place on no level that
/// [levelNames] knows is still drawn, under [noLevel].
List<DeskGridEntry> deskGridEntries(
  List<DeskPlace> rows,
  Map<String, String> levelNames, {
  required String noLevel,
}) {
  String? groupOf(DeskPlace place) =>
      levelNames.containsKey(place.levelId) ? place.levelId : null;
  final headers = {for (final r in rows) groupOf(r)}.length > 1;
  final out = <DeskGridEntry>[];
  var first = true;
  String? current;
  for (final place in rows) {
    final group = groupOf(place);
    if (headers && (first || group != current)) {
      current = group;
      out.add(DeskGridEntry.header(levelNames[group] ?? noLevel));
    }
    first = false;
    out.add(DeskGridEntry.place(place));
  }
  return out;
}

/// The key of the row of place [id].
@visibleForTesting
Key deskRowKey(String id) => ValueKey('desk-row-$id');

/// A row of a places-down grid: the guards measure it as a table row (the
/// mouse hits its regions at 36, a keyboard reaches every one).
class DeskGridRow extends StatelessWidget {
  const DeskGridRow({
    required this.placeId,
    required this.width,
    required this.child,
    super.key,
  });

  final String placeId;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    key: deskRowKey(placeId),
    width: width,
    height: DeskCalendarMetrics.rowHeight,
    child: child,
  );
}

/// #4815 -- what a place's row says: its name, and its kind before a name that is a number alone ("Seat 15", never
/// a bare "15").
@visibleForTesting
String deskPlaceLabel(AppLocalizations l10n, DeskPlace place) {
  final seat = place.seat;
  if (seat == null || !RegExp(r'^\s*\d+\s*$').hasMatch(place.name)) return place.name;
  return '${deskKindWords(l10n, seat.resourceKind)} ${place.name.trim()}';
}

/// The name of a place, in the column at a grid's start.
class DeskPlaceName extends StatelessWidget {
  const DeskPlaceName(this.entry, {super.key});

  final DeskGridEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final header = entry.header;
    return SizedBox(
      width: DeskCalendarMetrics.placeColumn,
      height: entry.height,
      child: ColoredBox(
        color: header == null ? theme.colorScheme.surface : theme.colorScheme.surfaceContainerHigh,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: Text(
              header ?? deskPlaceLabel(context.l10n, entry.place!),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: header == null
                  ? theme.textTheme.bodyMedium
                  : theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
