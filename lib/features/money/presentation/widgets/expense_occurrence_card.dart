// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- one presented occurrence of a recurring expense on the Payments face.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/cents.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/schedule_expense.dart';
import '../../domain/expense_schedule.dart';
import '../../providers/expense_schedule_providers.dart';
import '../../providers/money_providers.dart';
import 'expense_schedule_refresh.dart';

/// One presented occurrence on the Payments face: due date, amount
/// (editable), the mandatory explanation when it differs, confirm — and
/// the rejected state with its resend.
class ExpenseOccurrenceCard extends ConsumerStatefulWidget {
  const ExpenseOccurrenceCard(this.occurrence, this.currency, {super.key});

  final ExpenseOccurrence occurrence;
  final MoneyFormat currency;

  @override
  ConsumerState<ExpenseOccurrenceCard> createState() =>
      _ExpenseOccurrenceCardState();
}

class _ExpenseOccurrenceCardState extends ConsumerState<ExpenseOccurrenceCard> {
  late final TextEditingController _amount = TextEditingController(
    text: centsToMajor(widget.occurrence.amountCents),
  ); // #1140
  final _reason = TextEditingController();
  final _note = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final o = widget.occurrence;
    final scheduled = o.scheduledAmountCents;
    final cents = appFormatOf(context).parseMinor(_amount.text);
    final rejected = o.status == OccurrenceStatus.rejected;
    // #1449 — the rule the command applies, read here to show the field.
    final explain = needsExplanation(o, cents);
    final dates = appFormatOf(context).dates(DateShape.date);
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: ValueKey('occurrence-${o.id}'),
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  rejected
                      ? Icons.replay_circle_filled_outlined
                      : Icons.event_repeat_outlined,
                  size: 18,
                  color: rejected ? scheme.error : scheme.primary,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    '${o.scheduleTitle} · ${dates.format(o.dueOn)}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                HelpDot(
                  l10n.helpTopicScheduledExpenses,
                  anchor: HelpAnchor.expenseSchedule,
                ),
              ],
            ),
            if (rejected)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  l10n.occurrenceRejected,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: scheme.error),
                ),
              ),
            const SizedBox(height: AppSpacing.sm),
            AppTextField(
              key: ValueKey('occurrence-amount-${o.id}'),
              controller: _amount,
              label: l10n.moneyAmountLabel,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              suffixText: widget.currency.currencyName,
              helper: scheduled == null
                    ? null
                    : (l10n.occurrenceScheduledAmount(
                        widget.currency.formatMinor(scheduled),
                      )),
            ),
            if (explain) ...[
              const SizedBox(height: AppSpacing.sm),
              AppTextField(
                key: ValueKey('occurrence-reason-${o.id}'),
                controller: _reason,
                label: l10n.occurrenceReasonLabel,
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                key: ValueKey('occurrence-confirm-${o.id}'),
                onPressed: _confirm,
                child: Text(
                  rejected ? (l10n.occurrenceResend) : (l10n.occurrenceConfirm),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// #1449 — the command decides what this amount means and refuses the
  /// write the rule forbids; the sheet says which answer it was.
  Future<void> _confirm() async {
    final l10n = context.l10n;
    final workspaceId = widget.occurrence.workspaceId;
    OccurrenceAnswer? answer;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'confirm expense occurrence failed',
      errorText: l10n.workspaceGenericError,
      action: () async {
        answer = await ref
            .read(expenseScheduleCommandProvider)
            .answer(
              occurrence: widget.occurrence,
              amountCents: appFormatOf(context).parseMinor(_amount.text),
              reason: _reason.text,
            );
      },
    );
    if (!mounted) return;
    // Also without an answer, or when it was answered from elsewhere: the page then shows what became of it.
    if (!ok) return _readAgain(workspaceId);
    switch (answer) {
      case OccurrenceAnswer.noAmount || null:
        return;
      case OccurrenceAnswer.explanationMissing:
        AppSnack.error(context, l10n.occurrenceReasonMissing);
        return;
      case OccurrenceAnswer.forValidation:
        AppSnack.success(context, l10n.occurrenceSentForValidation);
      case OccurrenceAnswer.settled:
        AppSnack.success(context, l10n.occurrenceAdded);
    }
    _readAgain(workspaceId);
  }

  void _readAgain(String workspaceId) {
    ref.invalidate(expenseOccurrencesProvider(workspaceId));
    refreshExpenseDecisions(ref);
  }
}
