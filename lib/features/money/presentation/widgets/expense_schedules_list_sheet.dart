// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the list of MY recurring expenses with their state, and the door to a new one.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/fact_line.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/business_day.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/schedule_expense.dart';
import '../../domain/business_contract.dart';
import '../../domain/expense_schedule.dart';
import '../../providers/expense_schedule_providers.dart';
import '../../providers/money_providers.dart';
import '../settlement_texts.dart';
import 'expense_schedule_create_sheet.dart';
import 'expense_schedule_texts.dart';
import 'expense_vat_fields.dart';
import 'lease_commitments_sheet.dart';
import 'schedule_supplier_field.dart';

/// The list of MY schedules with their state, and the door to a new one.
Future<void> showExpenseSchedulesSheet(
  BuildContext context,
  WidgetRef ref,
  MoneyFormat currency,
) async {
  final workspace = ref.read(currentWorkspaceProvider).value;
  if (workspace == null) return;
  final dates = appFormatOf(context).dates(DateShape.date);
  await showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _SchedulesSheet(
      workspaceId: workspace.id,
      currency: currency,
      dates: dates,
    ),
  );
}

class _SchedulesSheet extends ConsumerWidget {
  const _SchedulesSheet({
    required this.workspaceId,
    required this.currency,
    required this.dates,
  });

  final String workspaceId;
  final MoneyFormat currency;
  final DateFormat dates;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final schedules =
        ref.watch(expenseSchedulesProvider(workspaceId)).value ??
        const <ExpenseSchedule>[];
    final finished = schedules.where((s) => !scheduleStillFires(s)).toList();
    return SheetShell(
      title: l10n.scheduledExpensesTitle,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.scheduledExpensesIntro,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            HelpDot(
              l10n.helpTopicScheduledExpenses,
              anchor: HelpAnchor.expenseSchedule,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        if (schedules.isEmpty)
          Padding(
            padding: AppSpacing.mdAll,
            child: Text(l10n.scheduledExpensesEmpty),
          ),
        // #1059 — the list answers "what does the space pay for", and a
        // rejected or ended schedule is not something the space pays
        // for: it can never produce another due date. Left in place it
        // sat beside the live one, same title, same amount, differing
        // only by a cadence you had to read carefully.
        //
        // Hidden, not destroyed: a rejection is a decision with a
        // validator behind it and belongs in the record.
        for (final s in schedules.where(scheduleStillFires))
          _LiveSchedule(
            s,
            workspaceId: workspaceId,
            currency: currency,
            dates: dates,
          ),
        const SizedBox(height: AppSpacing.sm),
        FilledButton.icon(
          key: const ValueKey('schedule-new'),
          icon: const Icon(Icons.event_repeat_outlined),
          label: Text(l10n.scheduleNew),
          onPressed: () async {
            final created = await whenExpenseVatRead(
              context,
              ref,
              unopened: false,
              () => _create(context, ref),
            );
            if (created && context.mounted) {
              ref.invalidate(expenseSchedulesProvider(workspaceId));
            }
          },
        ),
        if (finished.isNotEmpty)
          ExpansionTile(
            key: const ValueKey('schedule-finished'),
            tilePadding: EdgeInsets.zero,
            title: Text(
              l10n.scheduledExpensesFinished(finished.length),
              style: Theme.of(context).textTheme.labelLarge,
            ),
            children: [
              for (final s in finished)
                ListTile(
                  key: ValueKey('schedule-${s.id}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(scheduleTitle(l10n, dates.format, s)),
                  subtitle: Text(
                    '${currency.formatMinor(s.amountCents)} · '
                    '${scheduleRuleText(l10n, s, dates)}\n'
                    '${scheduleStatusText(l10n, s.status)}',
                  ),
                  isThreeLine: true,
                ),
            ],
          ),
      ],
    );
  }
}

extension on _SchedulesSheet {
  /// The creation form, for the workspace as it is read now (none: nothing to create).
  Future<bool> _create(BuildContext context, WidgetRef ref) async {
    final ws = ref.read(currentWorkspaceProvider).value;
    if (ws == null) return false;
    return showCreateExpenseScheduleSheet(context, ref, currency, (
      id: ws.id,
      vatRegime: ws.vatRegime,
      countryCode: ws.countryCode,
    ));
  }
}

/// A schedule the space still pays for: its amount, rule, supplier, state and next due date, and its end.
class _LiveSchedule extends ConsumerWidget {
  const _LiveSchedule(
    this.s, {
    required this.workspaceId,
    required this.currency,
    required this.dates,
  });

  final ExpenseSchedule s;
  final String workspaceId;
  final MoneyFormat currency;
  final DateFormat dates;

  /// Whether this person ends it here: a person's own schedule as before, a contract of the business with the right to
  /// manage purchases. The cost of a lease or a rented room ends with its lease or room.
  bool _mayEnd(WidgetRef ref) =>
      s.contractId == null || (s.isBusinessContract && ref.watch(mayEndBusinessContractsProvider));

  /// Ends it: a contract of the business on the business's own day, a person's schedule at once.
  Future<void> _end(WidgetRef ref) async {
    final schedules = ref.read(expenseScheduleCommandProvider);
    if (!s.isBusinessContract) {
      await schedules.end(s);
      return;
    }
    final today = businessDateOf(
      ref.read(clockProvider).now(),
      ref.read(readyWorkspaceContextProvider)?.calendar.timezone,
    );
    final outcome = await schedules.endContract(schedule: s, endsOn: today, requestId: newRequestId());
    if (outcome != BusinessContractEndOutcome.ended) throw StateError('the contract was not ended: ${outcome.name}');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final tile = ListTile(
      key: ValueKey('schedule-${s.id}'),
      contentPadding: EdgeInsets.zero,
      title: Text(scheduleTitle(l10n, dates.format, s)),
      subtitle: Text(
        '${factLine(l10n, [currency.formatMinor(s.amountCents), scheduleRuleText(l10n, s, dates), schedulePays(l10n, scheduleSupplierName(ref, workspaceId, s.supplierId)), if (s.isBusinessContract) l10n.scheduleBusinessPays])}\n'
        '${factLine(l10n, [scheduleStatusText(l10n, s.status), if (s.nextDue != null) l10n.scheduleNextDue(dates.format(s.nextDue!))])}',
      ),
      isThreeLine: true,
      trailing: canEndSchedule(s.status) && _mayEnd(ref)
          ? IconButton(
              key: ValueKey('schedule-cancel-${s.id}'),
              tooltip: l10n.scheduleCancel,
              icon: const Icon(Icons.stop_circle_outlined),
              onPressed: () async {
                final ok = await runGuarded(
                  context,
                  domain: 'money',
                  message: 'cancel expense schedule failed',
                  errorText: l10n.workspaceGenericError,
                  action: () => _end(ref),
                );
                if (ok) {
                  ref.invalidate(expenseSchedulesProvider(workspaceId));
                }
              },
            )
          : null,
    );
    if (!s.isBusinessContract) return tile;
    // #5203 -- a contract the business pays: its due dates, and its supplier's bills matched to them
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        tile,
        TextButton(
          key: ValueKey('schedule-commitments-${s.id}'),
          onPressed: () => showBusinessContractCommitmentsSheet(
            context,
            s,
            currencyCode: currency.code,
            canMatch: ref.read(mayCapturePurchasesProvider),
          ),
          child: Text(l10n.leaseCommitments),
        ),
      ],
    );
  }
}
