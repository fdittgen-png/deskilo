// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367 (CS5) -- the day close: someone who may see the finances closes the business day once every till is closed, and
// reads the report: the sessions with their differences and reasons, the takings by tender and by tax rate, the cash paid in
// and out, the refunds and the range of receipt numbers. The report is the server's immutable record; this screen only says
// it. It is the business record, not a country's legal day close.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/backend/sent_requests.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/dashboard_grid.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/cash_reason.dart';
import '../../domain/till_day.dart';
import '../../providers/business_day_provider.dart';
import '../../providers/till_drawer_providers.dart';
import '../widgets/small_business_notice.dart';
import 'day_report_view.dart';
import 'drawer_text.dart';

/// The day-close screen over [workspaceId], in [currency].
class TillDayScreen extends ConsumerStatefulWidget {
  const TillDayScreen({super.key, required this.workspaceId, required this.currency});

  final String? workspaceId;
  final String currency;

  @override
  ConsumerState<TillDayScreen> createState() => _TillDayScreenState();
}

class _TillDayScreenState extends ConsumerState<TillDayScreen> {
  /// One request id for the day being closed: a retry after a lost answer is answered, not made twice.
  final String _requestId = newRequestId();
  bool _closing = false;
  Object? _problem;

  Future<void> _close(String workspaceId, String day) async {
    setState(() {
      _closing = true;
      _problem = null;
    });
    try {
      final report = await sentRequests.send(
        _requestId,
        () => ref.read(tillDrawerPortProvider).closeDay(workspaceId, requestId: _requestId, businessDate: day),
      );
      ref.invalidate(dayClosesProvider(workspaceId));
      final reasons = await _reasons(workspaceId);
      if (!mounted) return;
      setState(() => _closing = false);
      await showDayReport(context, report, currency: widget.currency, reasons: reasons);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the till drawer refused', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _closing = false;
        _problem = e;
      });
    }
  }

  /// #4514 -- the reasons a difference is said by; a report is still shown when they cannot be read (each said as stored).
  Future<List<CashReason>> _reasons(String workspaceId) async {
    try {
      return await ref.read(cashReasonsProvider(workspaceId).future);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the cash reasons were not read', error: e, stackTrace: st);
      return const [];
    }
  }

  Future<void> _read(String workspaceId, DayCloseRow row) async {
    try {
      final report = await ref.read(tillDrawerPortProvider).dayReport(workspaceId, dayCloseId: row.id);
      final reasons = await _reasons(workspaceId);
      if (!mounted) return;
      await showDayReport(context, report, currency: widget.currency, reasons: reasons);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the till drawer refused', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() => _problem = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspaceId = widget.workspaceId;
    final format = appFormatOf(context);
    final today = ref.watch(businessDayProvider);
    final day = isoDay(today);
    // #4795 slice 8 -- a dashboard: the day to close and the figures of the closed days as tiles, the closed days in
    // a table below (cards on a phone); closing the day worded in the bar
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.tillDayTitle,
        actions: [
          pageBarAction(
            key: const ValueKey('day-close'),
            label: l10n.tillDayOpen,
            onPressed: _closing || workspaceId == null ? null : () => _close(workspaceId, day),
          ),
          HelpDot(l10n.tillDayTitle, anchor: MoneyHelpAnchor.moneyTillDrawerDayClose),
        ],
      ),
      body: workspaceId == null
          ? const LoadingView()
          : Padding(
              padding: AppSpacing.gutterAll,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: MasterListMetrics.introMaxWidth),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l10n.tillDayToday(format.isoDay(day)), style: Theme.of(context).textTheme.titleMedium),
                          const FormGap.small(),
                          Text(l10n.tillDayHelp),
                          if (_problem != null) ...[
                            const FormGap.small(),
                            Text(drawerProblemText(l10n, _problem!), key: const ValueKey('day-problem'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                          ],
                        ],
                      ),
                    ),
                  ),
                  // a business that sells only here never opens Invoicing; the notice scrolls, so the days keep their place
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height / 3),
                    child: const SingleChildScrollView(child: OpenBusinessSmallBusinessNotice()),
                  ),
                  const FormGap(),
                  Expanded(child: _Closes(workspaceId: workspaceId, onRead: (r) => _read(workspaceId, r))),
                ],
              ),
            ),
    );
  }
}

class _Closes extends ConsumerWidget {
  const _Closes({required this.workspaceId, required this.onRead});

  final String workspaceId;
  final void Function(DayCloseRow) onRead;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return AsyncReadBody<List<DayCloseRow>>(
      value: ref.watch(dayClosesProvider(workspaceId)),
      isEmpty: (rows) => rows.isEmpty,
      refusal: (e) => drawerRefusalWords(l10n, e),
      retryKey: const ValueKey('day-closes-retry'),
      onRetry: () => ref.invalidate(dayClosesProvider(workspaceId)),
      data: (rows) {
        // the figures only once the closed days are read: a count of none is an answer, never a failed read
        final last = rows.isEmpty ? null : rows.reduce((a, b) => a.businessDate.compareTo(b.businessDate) >= 0 ? a : b);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DashboardGrid(
              minTileWidth: kpiTileMinWidth,
              children: [
                KpiTile(label: l10n.tillDayPast, figure: '${rows.length}', figureKey: const ValueKey('day-count')),
                if (last != null)
                  KpiTile(
                    label: l10n.tillDayLastClose,
                    figure: format.isoDay(last.businessDate),
                    note: last.number,
                    figureKey: const ValueKey('day-last'),
                  ),
              ],
            ),
            const FormGap(),
            Expanded(
              child: RecordsTable<DayCloseRow>(
                tableId: 'till-day-closes',
                rows: rows,
                keyOf: (r) => r.id,
                searchText: (r) => '${r.number} ${format.isoDay(r.businessDate)}',
                onOpen: onRead,
                empty: Text(l10n.tillDayNone, key: const ValueKey('day-none')),
                columns: [
                  RecordColumn(
                    id: 'number',
                    label: l10n.invoiceRegisterNumber,
                    kind: RecordColumnKind.documentNumber,
                    rank: 0,
                    cell: (context, r) => Text(r.number, key: ValueKey('day-row-${r.id}')),
                    sortKey: (r) => r.number,
                    sortsAsWritten: true,
                  ),
                  RecordColumn(
                    id: 'day',
                    label: l10n.calendarDay,
                    kind: RecordColumnKind.date,
                    rank: 1,
                    flex: 2,
                    cell: (context, r) => Text(format.isoDay(r.businessDate)),
                    sortKey: (r) => r.businessDate,
                  ),
                ],
                cardBuilder: (context, r) => ListTile(
                  key: ValueKey('day-row-${r.id}'),
                  title: Text(l10n.tillDayItem(r.number, format.isoDay(r.businessDate))),
                  trailing: const Icon(Icons.chevron_right),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
