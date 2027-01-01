// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 3 -- one table for every list of names a business keeps in its own order and retires rather than
// deletes: the expense categories (#4512), the service categories (#4529) and the contact roles of suppliers (#4518).
// The rows in the business's order (the retired ones after them), each with its place, its name and whether it is
// built in or retired; "In use" and "Retired" as chips. A row opens its edit task; moving up and down, retiring and
// bringing back are the row's actions (the desk's row menu, the phone card's buttons), keyed `<prefix>-<action>-<id>`.
// The retire and bring-back actions and the "In use" / "Retired" chips are the kit's (master_list_page.dart).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/records_table.dart';

/// One name as the table reads it.
typedef OrderedName = ({String id, String name, bool builtIn, bool retired});

/// What the rows of an ordered list do: [open] its edit task (null [T] for a new one), [move] an in-use name from
/// one place to another of [active], [retire] or bring one back, and [retry] a failed read.
@immutable
class OrderedNameChanges<T> {
  const OrderedNameChanges({required this.open, required this.move, required this.retire, required this.retry});

  final void Function(T? row) open;
  final void Function(List<T> active, int from, int to) move;
  final void Function(T row, {required bool retired}) retire;
  final VoidCallback retry;
}

/// The names of [read] as a records table; [of] reads a row, [prefix] keys its parts, [empty] is said when the
/// business keeps none.
class OrderedNamesTable<T> extends StatelessWidget {
  const OrderedNamesTable({
    required this.prefix,
    required this.read,
    required this.of,
    required this.changes,
    required this.empty,
    super.key,
  });

  final String prefix;
  final AsyncValue<List<T>> read;
  final OrderedName Function(T row) of;
  final OrderedNameChanges<T> changes;
  final Widget empty;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final all = read.recordRows;
    final active = [
      for (final r in all)
        if (!of(r).retired) r,
    ];
    // The business's order: the in-use names first, as kept; the retired after them.
    final rows = [...active, for (final r in all) if (of(r).retired) r];
    final place = {for (final (i, r) in active.indexed) of(r).id: i};
    String state(T r) => of(r).retired
        ? l10n.expenseCategoryRetiredMark
        : of(r).builtIn
        ? l10n.expenseCategoryBuiltInMark
        : '';
    List<RecordAction<T>> actions(T r) {
      final i = place[of(r).id];
      return [
        if (i == null)
          ...retireActions<T>(l10n, retired: true, run: changes.retire)
        else ...[
          if (i > 0)
            RecordAction(
              id: 'up',
              label: l10n.expenseCategoryMoveUp,
              icon: Icons.arrow_upward,
              onRun: (_) => changes.move(active, i, i - 1),
            ),
          if (i < active.length - 1)
            RecordAction(
              id: 'down',
              label: l10n.expenseCategoryMoveDown,
              icon: Icons.arrow_downward,
              onRun: (_) => changes.move(active, i, i + 1),
            ),
          ...retireActions<T>(l10n, retired: false, run: changes.retire),
        ],
      ];
    }

    return RecordsTable<T>(
      tableId: prefix,
      rows: rows,
      state: read.recordsState,
      error: read.error,
      onRetry: changes.retry,
      keyOf: (r) => of(r).id,
      nameOf: (r) => of(r).name,
      searchText: (r) => of(r).name,
      onOpen: (r) {
        if (!of(r).retired) changes.open(r);
      },
      empty: Center(child: empty),
      chips: retiredChips(l10n, (r) => of(r).retired),
      columns: [
        RecordColumn(
          id: 'place',
          label: l10n.masterListPlace,
          kind: RecordColumnKind.number,
          rank: 1,
          sortKey: (r) => place[of(r).id] ?? active.length,
          cell: (_, r) => Text(switch (place[of(r).id]) {
            final i? => '${i + 1}',
            null => '',
          }),
        ),
        RecordColumn(
          id: 'name',
          label: l10n.expenseCategoryName,
          flex: 4,
          hideable: false,
          sortKey: (r) => of(r).name,
          cell: (_, r) => Text(of(r).name, key: ValueKey('$prefix-open-${of(r).id}'), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(id: 'state', label: l10n.masterListState, kind: RecordColumnKind.state, rank: 0, flex: 2, cell: (_, r) => Text(state(r))),
      ],
      rowActions: actions,
      cardBuilder: (context, r) => RecordCard<T>(
        key: ValueKey('$prefix-open-${of(r).id}'),
        row: r,
        title: of(r).name,
        subtitle: state(r).isEmpty ? null : state(r),
        actions: actions(r),
        keyOf: (a) => ValueKey('$prefix-${a.id}-${of(r).id}'),
      ),
    );
  }
}
