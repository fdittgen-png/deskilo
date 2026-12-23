// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fees of a month at the desk: every supplier that sends a teacher, how its statement stands, and what is still to settle.
// A row opens the statement of that supplier and month.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/ui/calendar/period_button.dart';
import '../../../core/ui/kit/master_list_page.dart';
import '../../../core/ui/kit/records_table.dart';
import '../../../core/ui/kit/status_chip.dart';
import '../../money/providers/business_day_provider.dart'
    show businessDayProvider;
import '../../workspace/providers/workspace_providers.dart'
    show currentWorkspaceProvider;
import '../providers/session_fee_providers.dart';
import 'session_fee_words.dart';

/// The month a page of fees opens on: the one [asked] lies in, or the last that is over on [today], the one to confirm.
DateTime feeMonthOf(DateTime? asked, DateTime today) => asked == null
    ? DateTime(today.year, today.month - 1)
    : DateTime(asked.year, asked.month);

/// The address of the statement of [supplierId] for the month that starts on [month].
String sessionFeeStatementLocation(String supplierId, DateTime month) => Uri(
  path: '${Routes.moneyFeeStatements}/${Uri.encodeComponent(supplierId)}',
  queryParameters: {SessionFeeStatementsScreen.monthQuery: isoDay(month)},
).toString();

/// `/money/fee-statements`.
class SessionFeeStatementsScreen extends ConsumerStatefulWidget {
  const SessionFeeStatementsScreen({super.key, this.month});

  /// The query parameter naming a day of the month shown.
  static const monthQuery = 'month';

  /// A day of the month to open; null for the last month that is over.
  final DateTime? month;

  @override
  ConsumerState<SessionFeeStatementsScreen> createState() =>
      _SessionFeeStatementsScreenState();
}

class _SessionFeeStatementsScreenState
    extends ConsumerState<SessionFeeStatementsScreen> {
  late DateTime _month = feeMonthOf(
    widget.month,
    ref.read(businessDayProvider),
  );

  /// Shows the month [day] lies in.
  void _show(DateTime day) =>
      setState(() => _month = DateTime(day.year, day.month));

  /// Opens the statement of [supplier], and reads the month again on the way back.
  Future<void> _open(String workspaceId, FeeSupplier supplier) async {
    await context.push<void>(sessionFeeStatementLocation(supplier.id, _month));
    if (mounted) refreshFees(ref.invalidate, workspaceId);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final today = ref.watch(businessDayProvider);
    final next = DateTime(_month.year, _month.month + 1);
    return MasterListPage(
      title: l10n.sessionFeesTitle,
      intro: l10n.sessionFeesIntro,
      actions: [HelpDot(l10n.sessionFeesTitle, anchor: HelpAnchor.sessionFees)],
      table: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                key: const ValueKey('fees-month-previous'),
                tooltip: l10n.sessionFeesPreviousMonth,
                icon: const Icon(Icons.chevron_left),
                onPressed: () => _show(DateTime(_month.year, _month.month - 1)),
              ),
              Flexible(
                child: PeriodButton(
                  day: _month,
                  onPick: _show,
                  child: Text(
                    appFormatOf(context)
                        .dates(DateShape.monthYear)
                        .format(_month),
                    key: const ValueKey('fees-month'),
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('fees-month-next'),
                tooltip: l10n.sessionFeesNextMonth,
                icon: const Icon(Icons.chevron_right),
                // a month that has not begun has no statement
                onPressed: next.isAfter(today) ? null : () => _show(next),
              ),
            ],
          ),
          Expanded(
            child: workspaceId == null
                ? const SizedBox.shrink()
                : SessionFeeSuppliersTable(
                    read: ref.watch(
                      sessionFeeMonthProvider((
                        workspaceId: workspaceId,
                        month: _month,
                      )),
                    ),
                    onRetry: () => ref.invalidate(sessionFeeMonthProvider),
                    onOpen: (s) => unawaited(_open(workspaceId, s)),
                  ),
          ),
        ],
      ),
    );
  }
}

/// The suppliers of a month as a records table, cards on a phone.
class SessionFeeSuppliersTable extends StatelessWidget {
  const SessionFeeSuppliersTable({
    super.key,
    required this.read,
    required this.onRetry,
    required this.onOpen,
  });

  final AsyncValue<FeeStatementsRead> read;
  final VoidCallback onRetry;
  final ValueChanged<FeeSupplier> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final month = read.value;
    SessionFeeStatement? of(FeeSupplier s) => month?.of(s.id);
    FeeStanding standing(FeeSupplier s) => FeeStanding.of(of(s));
    String total(FeeSupplier s) => switch (of(s)) {
      final t? => format.money(t.totalMinor, currency: t.currency),
      null => '',
    };
    return RecordsTable<FeeSupplier>(
      tableId: 'session-fees',
      rows: month?.suppliers ?? const [], // empty-ok: the table shows loading or failed while it is not read
      state: switch (read) {
        AsyncData() => RecordsState.ready,
        AsyncError() => RecordsState.failed,
        _ => RecordsState.loading,
      },
      error: read.error,
      onRetry: onRetry,
      keyOf: (s) => s.id,
      nameOf: (s) => s.name,
      searchText: (s) => [s.name, ...s.teachers].join(' '),
      onOpen: onOpen,
      empty: Center(
        child: Text(l10n.sessionFeesEmpty, key: const ValueKey('fees-empty')),
      ),
      initialQuery: const RecordsQuery(sortColumn: 'supplier'),
      columns: [
        RecordColumn(
          id: 'supplier',
          label: l10n.purchasesSupplier,
          flex: 3,
          hideable: false,
          sortKey: (s) => s.name.toLowerCase(),
          cell: (_, s) => Text(s.name, overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'teachers',
          label: l10n.sessionFeesTeachers,
          flex: 3,
          sortKey: (s) => s.teachers.join(', '),
          cell: (_, s) =>
              Text(s.teachers.join(', '), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'state',
          label: l10n.sessionFeesState,
          flex: 3,
          sortKey: (s) => standing(s).index,
          cell: (_, s) => StatusChip(
            label: feeStandingWord(l10n, standing(s)),
            tone: feeStandingTone(standing(s)),
          ),
        ),
        RecordColumn(
          id: 'open',
          label: l10n.sessionFeesToSettleColumn,
          numeric: true,
          flex: 2,
          sortKey: (s) => of(s)?.toSettle.length ?? 0,
          cell: (_, s) => Text('${of(s)?.toSettle.length ?? ''}'),
        ),
        RecordColumn(
          id: 'total',
          label: l10n.sessionFeeTotal,
          numeric: true,
          flex: 2,
          sortKey: (s) => of(s)?.totalMinor ?? 0,
          cell: (_, s) => Text(total(s)),
        ),
      ],
      cardBuilder: (context, s) => ListTile(
        key: ValueKey('fees-supplier-${s.id}'),
        title: Text(s.name, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          [
            feeStandingWord(l10n, standing(s)),
            if (of(s) != null) total(s),
          ].join(' · '),
        ),
      ),
    );
  }
}
