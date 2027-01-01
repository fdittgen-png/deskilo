// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2578 — the drill-through of the capacity figure: the bookings that make
// it, for the months it was read over, day by day, each opening its
// booking; narrowed to one level when the figure was. Reading them changes
// nothing; changing the opening hours stays
// the availability screen's own, permission-gated action.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/master_list_page.dart' show RecordsOfRead;
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../domain/reservation.dart' show reservationsArea;
import '../../providers/reservation_providers.dart';
import '../widgets/resource_row_info.dart' show BookedPlaceKindCell, placeKindOf;
import 'period_reservation_rows.dart';

class PeriodReservationsScreen extends ConsumerWidget {
  const PeriodReservationsScreen({
    super.key,
    required this.fromMonth,
    required this.toMonth,
    this.levelId,
  });

  /// `YYYY-MM`, both included.
  final String fromMonth;
  final String toMonth;

  /// The level the figure was narrowed to; null for the whole space.
  final String? levelId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final level = levelId;
    final named = level == null
        ? null
        : ref.watch(bookingLevelNameProvider(level));
    // A level the plan of this space does not hold (mistyped, deleted, or
    // another space's) lists nothing: the whole space is never shown in
    // its place.
    final foreign = named is AsyncData<String?> && named.value == null;
    final levelName = named?.value;
    final ask = (from: fromMonth, to: toMonth, level: level);
    final read = ref.watch(periodRowsProvider(ask));
    return Scaffold(
      appBar: pageBar(context,
        // Opened by its address with no months: the page is named, never
        // "Bookings of" with nothing after it.
        title: fromMonth.isEmpty
            ? l10n.calendarKindReservation
            : fromMonth == toMonth || toMonth.isEmpty
            ? l10n.periodReservationsTitle(fromMonth)
            : l10n.periodReservationsTitle('$fromMonth – $toMonth'),
        bottom: levelName == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(kMinInteractiveDimension),
                child: Padding(
                  padding: AppSpacing.gutterAll,
                  child: Text(
                    l10n.periodReservationsLevel(levelName),
                    key: const ValueKey('period-reservations-level'),
                  ),
                ),
              ),
      ),
      body: foreign
          ? EmptyState(
              key: const ValueKey('period-reservations-unknown-level'),
              icon: Icons.layers_clear_outlined,
              title: l10n.periodReservationsUnknownLevel,
            )
          : Padding(
              padding: AppSpacing.gutterAll,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const UnreadableRowsNotice(areas: [reservationsArea]), // #3884 — empty is not unreadable
                  Expanded(child: _table(context, ref, read, ask)),
                ],
              ),
            ),
    );
  }

  /// #4795 slice 6 -- the bookings as a Records page: a table at the desk, cards on a phone, sorted by when they
  /// start, filtered by the place's kind; a row opens its booking.
  Widget _table(BuildContext context, WidgetRef ref, AsyncValue<List<PeriodRow>> read, PeriodAsk ask) {
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    final rows = read.recordRows;
    String when(PeriodRow r) =>
        '${format.date(r.booking.startsAt)} · ${format.time(r.booking.startsAt)}–${format.time(r.booking.endsAt)}';
    String place(PeriodRow r) => r.place ?? l10n.periodReservationsUnnamed;
    final kinds = {for (final r in rows) r.booking.id: placeKindOf(l10n, r.booking, r.seat)};
    final chips = {for (final k in kinds.values) k.id: k.words};
    return RecordsTable<PeriodRow>(
      tableId: 'period-reservations',
      rows: rows,
      state: read.recordsState,
      error: read.error,
      onRetry: () => ref.invalidate(periodRowsProvider(ask)),
      keyOf: (r) => r.booking.id,
      searchText: (r) => '${place(r)} ${kinds[r.booking.id]!.words} ${r.member}',
      onOpen: (r) => context.push(Routes.reservation(r.booking.id)),
      initialQuery: const RecordsQuery(sortColumn: 'when'),
      empty: Text(l10n.periodReservationsEmpty, key: const ValueKey('period-reservations-empty')),
      chips: [
        for (final MapEntry(key: id, value: words) in chips.entries)
          RecordChip(id: 'kind-$id', label: words, keeps: (r) => kinds[r.booking.id]!.id == id),
      ],
      columns: [
        RecordColumn(
          id: 'when',
          label: l10n.myReservationsColumnWhen,
          kind: RecordColumnKind.date,
          rank: 0,
          flex: 3,
          sortKey: (r) => r.booking.startsAt,
          cell: (context, r) => Text(when(r)),
        ),
        RecordColumn(
          id: 'place',
          label: l10n.calendarDeskColumnPlace,
          rank: 1,
          flex: 2,
          sortKey: place,
          cell: (context, r) => Text(place(r), key: ValueKey('period-reservation-${r.booking.id}')),
        ),
        RecordColumn(
          id: 'kind',
          label: l10n.myReservationsColumnKind,
          flex: 3,
          sortKey: (r) => kinds[r.booking.id]!.words,
          cell: (context, r) => BookedPlaceKindCell(kind: kinds[r.booking.id]!),
        ),
        RecordColumn(
          id: 'member',
          label: l10n.calendarDeskColumnMember,
          rank: 0,
          flex: 2,
          sortKey: (r) => r.member,
          cell: (context, r) => Text(r.member),
        ),
      ],
      cardBuilder: (context, r) => ListTile(
        key: ValueKey('period-reservation-${r.booking.id}'),
        contentPadding: EdgeInsets.zero,
        title: Text(place(r)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BookedPlaceKindCell(kind: kinds[r.booking.id]!),
            Text('${r.member} · ${when(r)}'),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}
