// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the creation form of a recurring expense: what, how much, from when, how often, how long, and the VAT
// every occurrence carries (#2357).
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../events/providers/event_providers.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/schedule_expense.dart';
import '../../domain/expense_schedule.dart';
import '../../providers/money_providers.dart';
import 'expense_schedule_texts.dart';
import 'expense_vat_fields.dart';
import 'schedule_supplier_field.dart';

/// What the form holds while it is open.
class _ScheduleDraft {
  _ScheduleDraft(this.now) : startsOn = now;

  final title = TextEditingController();
  final amount = TextEditingController();
  final description = TextEditingController();
  final every = TextEditingController(text: '1');
  final times = TextEditingController();
  ScheduleUnit unit = ScheduleUnit.month;
  final DateTime now;
  DateTime startsOn;
  DateTime? endsOn;
  late DateRead starts = (date: startsOn, problem: null);
  DateRead ends = (date: null, problem: null);
  bool invalid = false;
  String? supplierId;
}

/// The open form: its draft, the workspace it schedules for, and the VAT it offers.
typedef _ScheduleForm = ({
  _ScheduleDraft draft,
  String workspaceId,
  MoneyFormat currency,
  List<VatRate> vatRates,
  ExpenseVatChoice vat,
});

/// The creation form: what, how much, from when, how often, how long.
Future<bool> showCreateExpenseScheduleSheet(
  BuildContext context,
  WidgetRef ref,
  MoneyFormat currency,
) async {
  final l10n = context.l10n;
  final workspace = ref.read(currentWorkspaceProvider).value;
  if (workspace == null) return false;
  final draft = _ScheduleDraft(ref.read(clockProvider).now());
  // #2357 — the VAT every occurrence will carry.
  final vatRates = await expenseVatRates(ref, workspace.vatRegime);
  if (!context.mounted) return false;
  final vat = ExpenseVatChoice.of(
    ref,
    workspace.countryCode,
    FormControllers({'deductible': '100'}),
    keyPrefix: 'schedule',
  );
  final form = (
    draft: draft,
    workspaceId: workspace.id,
    currency: currency,
    vatRates: vatRates,
    vat: vat,
  );

  final submitted = await showAppSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) => SheetShell(
        title: l10n.scheduleNew,
        children: _scheduleFields(context, form, setSheetState),
      ),
    ),
  );
  if (submitted != true || !context.mounted) return false;
  return _createSchedule(context, ref, form);
}

/// The form's fields, in the order a person answers them.
List<Widget> _scheduleFields(
  BuildContext context,
  _ScheduleForm form,
  StateSetter setSheetState,
) {
  final l10n = context.l10n;
  final (:draft, :workspaceId, :currency, :vatRates, :vat) = form;
  return [
    Align(
      alignment: Alignment.centerRight,
      child: HelpDot(
        l10n.helpTopicScheduledExpenses,
        anchor: HelpAnchor.expenseSchedule,
      ),
    ),
    TextField(
      key: const ValueKey('schedule-title'),
      controller: draft.title,
      autofocus: true,
      decoration: InputDecoration(labelText: l10n.scheduleTitleLabel),
    ),
    const SizedBox(height: AppSpacing.md),
    AppAmountField(
      key: const ValueKey('schedule-amount'),
      controller: draft.amount,
      label: l10n.moneyAmountLabel,
      currency: currency.code,
      allowNegative: false,
      showProblem: draft.invalid,
    ),
    const SizedBox(height: AppSpacing.md),
    TextField(
      controller: draft.description,
      decoration: InputDecoration(labelText: l10n.moneyDescriptionLabel),
    ),
    ...expenseVatFields(
      l10n: l10n,
      currency: currency,
      rates: vatRates,
      choice: vat,
      amount: draft.amount.text,
      refresh: () => setSheetState(() {}),
    ),
    ScheduleSupplierField(
      key: const ValueKey('schedule-supplier-field'),
      workspaceId: workspaceId,
      value: draft.supplierId,
      onChanged: (v) => setSheetState(() => draft.supplierId = v),
    ),
    const SizedBox(height: AppSpacing.md),
    ScheduleStartsField(
      key: const ValueKey('schedule-starts'),
      now: draft.now,
      value: draft.starts.date,
      showProblem: draft.invalid,
      onChanged: (read) => setSheetState(() {
        draft.starts = read;
        draft.startsOn = read.date ?? draft.startsOn;
      }),
    ),
    Row(
      children: [
        Expanded(
          child: TextField(
            key: const ValueKey('schedule-every'),
            controller: draft.every,
            decoration: InputDecoration(labelText: l10n.scheduleEveryLabel),
            keyboardType: TextInputType.number,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: DropdownButtonFormField<ScheduleUnit>(
            key: const ValueKey('schedule-unit'),
            initialValue: draft.unit,
            decoration: InputDecoration(labelText: l10n.scheduleUnitLabel),
            items: [
              for (final u in ScheduleUnit.values)
                DropdownMenuItem(
                  value: u,
                  child: Text(scheduleUnitText(l10n, u)),
                ),
            ],
            onChanged: (v) => setSheetState(() => draft.unit = v ?? draft.unit),
          ),
        ),
      ],
    ),
    const SizedBox(height: AppSpacing.md),
    TextField(
      key: const ValueKey('schedule-times'),
      controller: draft.times,
      decoration: InputDecoration(labelText: l10n.scheduleTimesLabel),
      keyboardType: TextInputType.number,
    ),
    ScheduleEndsTile(
      key: const ValueKey('schedule-ends-tile'),
      startsOn: draft.startsOn,
      endsOn: draft.endsOn,
      showProblem: draft.invalid,
      onChanged: (read) => setSheetState(() {
        draft
          ..ends = read
          ..endsOn = read.date;
      }),
    ),
    const SizedBox(height: AppSpacing.sm),
    Text(
      l10n.scheduleValidationHint,
      style: Theme.of(context).textTheme.bodySmall,
    ),
    const SizedBox(height: AppSpacing.md),
    FilledButton(
      key: const ValueKey('schedule-submit'),
      onPressed: () => submitScheduleEntries(
        context,
        starts: draft.starts,
        ends: draft.ends,
        amount: draft.amount.text,
        currency: currency.code,
        onUnread: () => setSheetState(() => draft.invalid = true),
      ),
      child: Text(l10n.scheduleSubmit),
    ),
  ];
}

/// The submitted form, written: refused with the reason when it lacks a fact, else scheduled and sent for
/// validation.
Future<bool> _createSchedule(
  BuildContext context,
  WidgetRef ref,
  _ScheduleForm form,
) async {
  final l10n = context.l10n;
  final (draft, workspaceId, vat) = (form.draft, form.workspaceId, form.vat);
  final cents = appFormatOf(context).parseMinor(draft.amount.text);
  // #1449 — the command refuses it and writes nothing; the sheet says so.
  if (!isSchedulable(title: draft.title.text, amountCents: cents)) {
    AppSnack.error(context, l10n.scheduleMissingFields);
    return false;
  }
  final vatProblem = vat.problem(l10n, appFormatOf(context).locale);
  if (vatProblem != null) {
    AppSnack.error(context, vatProblem);
    return false;
  }
  final ok = await runGuarded(
    context,
    domain: 'money',
    message: 'create expense schedule failed',
    errorText: l10n.workspaceGenericError,
    action: () => ref
        .read(expenseScheduleCommandProvider)
        .schedule(
          workspaceId: workspaceId,
          title: draft.title.text,
          amountCents: cents,
          startsOn: draft.startsOn,
          unit: draft.unit,
          every: int.tryParse(draft.every.text) ?? 1,
          repeatCount: int.tryParse(draft.times.text),
          endsOn: draft.endsOn,
          details: ScheduleDetails(
            description: draft.description.text.trim(),
            vat: vat.payload(appFormatOf(context).locale),
            supplierId: draft.supplierId,
          ),
        ),
  );
  if (!ok || !context.mounted) return false;
  AppSnack.success(context, l10n.schedulePending);
  ref.invalidate(eventsProvider);
  return true;
}
