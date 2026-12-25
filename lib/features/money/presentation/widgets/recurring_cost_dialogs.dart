// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two things a person does with a running recurring cost of the business: give it a new price from a day on, and end
// it. Both are sent while the form is open, so that a refusal stands under its field and nothing typed is lost.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/cents.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/workspace_currency.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/time/picker_windows.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../domain/business_contract.dart';
import '../../domain/recurring_cost.dart';
import '../../providers/money_providers.dart';

/// Asks the new price of [cost] and the first day it counts from; true once the server has it.
Future<bool> showRecurringPriceSheet(BuildContext context, RecurringCost cost) async =>
    await showTask<bool>(context, size: TaskSize.standard, builder: (_) => _PriceForm(cost: cost)) ?? false;

/// Asks the last day of [cost] and why it ends; true once the server has it.
Future<bool> showRecurringEndSheet(BuildContext context, RecurringCost cost) async =>
    await showTask<bool>(context, size: TaskSize.standard, builder: (_) => _EndForm(cost: cost)) ?? false;

/// A form that is sent while it is open. [O] is what the server's answer comes to.
abstract class _SentForm<W extends ConsumerStatefulWidget, O extends Object> extends ConsumerState<W> {
  /// One id per content, so that a send repeated after a lost answer is not done twice.
  String requestId = newRequestId();

  /// Why the last send was refused; null while nothing was.
  O? refusal;

  /// Whether a send was asked: the fields then say what they lack.
  bool read = false;

  /// Whether an answer is awaited.
  bool busy = false;

  /// Takes a changed entry: it is another request, and the refusal was about the one before.
  void changed(VoidCallback change) => setState(() {
    change();
    refusal = null;
    requestId = newRequestId();
  });

  /// Lets every field say what it lacks; nothing is sent.
  void showProblems() => setState(() => read = true);

  /// Runs [command]; closes the form and says [said] when the answer is [saved], keeps it open otherwise.
  Future<void> send(
    Future<O> Function() command, {
    required O saved,
    required String said,
    required String message,
  }) async {
    setState(() => read = busy = true);
    O? outcome;
    final reached = await runGuarded(
      context,
      domain: 'money',
      message: message,
      requestId: requestId,
      errorText: context.l10n.recurringCostNotSaved,
      action: () async => outcome = await command(),
    );
    if (!mounted) return;
    if (reached && outcome == saved) {
      AppSnack.success(context, said);
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      busy = false;
      refusal = reached ? outcome : null;
    });
  }
}

/// The form of a new price.
class _PriceForm extends ConsumerStatefulWidget {
  const _PriceForm({required this.cost});

  /// The contract that gets the price.
  final RecurringCost cost;

  @override
  ConsumerState<_PriceForm> createState() => _PriceFormState();
}

class _PriceFormState extends _SentForm<_PriceForm, BusinessContractChangeOutcome> {
  late final _amount = TextEditingController(text: centsToMajor(widget.cost.latest.amountCents));
  late DateRead _from = (
    date: widget.cost.nextDue ?? ref.read(clockProvider).now(),
    problem: null,
  );

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  /// Sends the price; closes only when it was saved.
  Future<void> _save() async {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final from = _from.date;
    final counts = from == null ? null : widget.cost.firstPeriodFrom(from);
    if (from == null || counts == null) return showProblems();
    await send(
      message: 'change business contract failed',
      saved: BusinessContractChangeOutcome.changed,
      said: l10n.recurringCostPriceSaved(format.dates(DateShape.date).format(counts)),
      () => ref
          .read(expenseScheduleCommandProvider)
          .changeContract(
            schedule: widget.cost.latest,
            amountCents: format.parseMinor(_amount.text),
            effectiveFrom: from,
            requestId: requestId,
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final dates = appFormatOf(context).dates(DateShape.date);
    final from = _from.date;
    final counts = from == null ? null : widget.cost.firstPeriodFrom(from);
    return SheetShell(
      title: l10n.recurringCostNewPrice,
      children: [
        AppAmountField(
          key: const ValueKey('recurring-price-amount'),
          controller: _amount,
          label: l10n.moneyAmountLabel,
          currency: WorkspaceCurrency.code,
          allowNegative: false,
          isRequired: true,
          showProblem: read,
          autofocus: true,
          onChanged: (_) => changed(() {}),
          error: switch (refusal) {
            BusinessContractChangeOutcome.amount => l10n.recurringCostAmountRefused,
            BusinessContractChangeOutcome.alreadyLive => l10n.recurringCostSamePriceLive,
            _ => null,
          },
        ),
        const FormGap(),
        AppDateField(
          key: const ValueKey('recurring-price-from'),
          label: l10n.recurringCostNewPriceFrom,
          value: from,
          first: widget.cost.latest.startsOn,
          last: ref.read(clockProvider).now().add(PickerWindows.nextTwoYears),
          isRequired: true,
          showProblem: read,
          onChanged: (day) => changed(() => _from = day),
          error: refusal == BusinessContractChangeOutcome.effectiveFrom
              ? l10n.recurringCostFromRefused
              : from != null && counts == null
              ? l10n.recurringCostNoPeriodLeft
              : null,
        ),
        if (counts != null) ...[
          const FormGap.small(),
          Text(l10n.recurringCostNewPriceCounts(dates.format(counts)), key: const ValueKey('recurring-price-counts')),
        ],
        if (refusal == BusinessContractChangeOutcome.refused) const _Refused(),
        const FormGap(),
        FilledButton(
          key: const ValueKey('recurring-price-save'),
          onPressed: busy ? null : _save,
          child: Text(l10n.recurringCostPriceSave),
        ),
      ],
    );
  }
}

/// The form of an end.
class _EndForm extends ConsumerStatefulWidget {
  const _EndForm({required this.cost});

  /// The contract that ends.
  final RecurringCost cost;

  @override
  ConsumerState<_EndForm> createState() => _EndFormState();
}

class _EndFormState extends _SentForm<_EndForm, BusinessContractEndOutcome> {
  final _reason = TextEditingController();
  late DateRead _last = (date: ref.read(clockProvider).now(), problem: null);

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  /// Sends the end; closes only when it was saved.
  Future<void> _save() async {
    final last = _last.date;
    if (last == null) return showProblems();
    await send(
      message: 'end business contract failed',
      saved: BusinessContractEndOutcome.ended,
      said: context.l10n.recurringCostEndSaved,
      () => ref
          .read(expenseScheduleCommandProvider)
          .endContract(schedule: widget.cost.latest, endsOn: last, reason: _reason.text, requestId: requestId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SheetShell(
      title: l10n.recurringCostEndTitle,
      children: [
        Text(l10n.recurringCostEndHint),
        const FormGap(),
        AppDateField(
          key: const ValueKey('recurring-end-day'),
          label: l10n.bookPeriodsTo,
          value: _last.date,
          first: widget.cost.since,
          last: ref.read(clockProvider).now().add(PickerWindows.tenYears),
          isRequired: true,
          showProblem: read,
          onChanged: (day) => changed(() => _last = day),
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('recurring-end-reason'),
          controller: _reason,
          label: l10n.recurringCostEndReason,
          maxLines: 3,
          minLines: 1,
          onChanged: (_) => changed(() {}),
          error: refusal == BusinessContractEndOutcome.reasonTooLong
              ? l10n.recurringCostReasonTooLong(contractEndReasonMax)
              : null,
        ),
        if (refusal == BusinessContractEndOutcome.refused) const _Refused(),
        const FormGap(),
        FilledButton(
          key: const ValueKey('recurring-end-save'),
          onPressed: busy ? null : _save,
          child: Text(l10n.recurringCostEnd),
        ),
      ],
    );
  }
}

/// What stands above the button when the server refused the whole request and not one field.
class _Refused extends StatelessWidget {
  const _Refused();

  @override
  Widget build(BuildContext context) => Padding(
    padding: AppSpacing.smAll,
    child: Text(
      context.l10n.recurringCostRefused,
      key: const ValueKey('recurring-refused'),
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}
