// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the creation form of a recurring expense: what, how much, from when, how often, how long, and the VAT
// every occurrence carries (#2357). #5203 -- and who pays it: the person, or the business (a contract).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/cents.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../application/schedule_expense.dart';
import '../../domain/business_contract.dart';
import '../../domain/expense_schedule.dart';
import '../../domain/schedule_cadence.dart';
import '../../providers/expense_schedule_providers.dart';
import '../../providers/money_providers.dart';
import 'expense_schedule_refresh.dart';
import 'expense_schedule_texts.dart';
import 'expense_vat_fields.dart';
import 'schedule_cadence_preview.dart';
import 'schedule_supplier_field.dart';

/// What the form holds while it is open, and its write once submitted.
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
  SchedulePayer payer = SchedulePayer.person;

  /// Whether the payer was decided where the form was opened: the choice is then not shown.
  bool payerDecided = false;

  /// One id per content: a repeated send of the same entries is the same request, changed entries are another one.
  String requestId = newRequestId();
  String? _sent;

  final everyFocus = FocusNode();
  final timesFocus = FocusNode();

  /// #5203 PR 3 -- what an approved bill recorded from a debit proposes: the business pays its supplier, the amount
  /// and the day; the person may change anything before it is saved.
  void propose(BusinessContractDraft proposal) {
    payer = SchedulePayer.business;
    supplierId = proposal.supplierId;
    title.text = proposal.title;
    if (proposal.amountCents case final cents?) amount.text = centsToMajor(cents);
    unit = proposal.unit;
    startsOn = proposal.startsOn;
    starts = (date: startsOn, problem: null);
  }

  /// #5217 -- the interval and the count as typed, read exactly: never "1" for a malformed interval, never "no
  /// limit" for a malformed count.
  CadenceNumber get everyRead => readScheduleEvery(every.text);
  CadenceNumber get timesRead => readScheduleRepeat(times.text);
  bool get cadenceRead => everyRead.problem == null && timesRead.problem == null;

  /// Puts the cursor on the first cadence entry that is not taken.
  void focusCadenceProblem() {
    if (everyRead.problem != null) {
      everyFocus.requestFocus();
    } else if (timesRead.problem != null) {
      timesFocus.requestFocus();
    }
  }

  /// The submitted form, written: refused with the reason when it lacks a fact, else scheduled for [workspaceId]
  /// and sent for validation.
  Future<bool> create(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    ExpenseVatChoice vat,
  ) async {
    final l10n = context.l10n;
    final cents = appFormatOf(context).parseMinor(amount.text);
    // #1449 — the command refuses it and writes nothing; the sheet says so.
    if (!isSchedulable(title: title.text, amountCents: cents)) {
      AppSnack.error(context, l10n.scheduleMissingFields);
      return false;
    }
    final every = everyRead.value;
    if (every == null || timesRead.problem != null) return false; // the sheet refused it already: nothing is sent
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
            title: title.text,
            amountCents: cents,
            startsOn: startsOn,
            unit: unit,
            every: every,
            repeatCount: timesRead.value,
            endsOn: endsOn,
            details: ScheduleDetails(
              description: description.text.trim(),
              vat: vat.payload(appFormatOf(context).locale),
              supplierId: supplierId,
            ),
          ),
    );
    if (!ok || !context.mounted) return false;
    AppSnack.success(context, l10n.schedulePending);
    refreshExpenseDecisions(ref);
    return true;
  }

  /// #5203 -- the submitted form as a contract the business pays itself: refused with the reason when it lacks its
  /// supplier or a fact, else saved, its supplier's bills matched to it under Commitments.
  Future<bool> contract(BuildContext context, WidgetRef ref, String workspaceId) async {
    final l10n = context.l10n;
    final every = everyRead.value;
    if (every == null || timesRead.problem != null) return false; // the sheet refused it already: nothing is sent
    final draft = BusinessContractDraft(
      supplierId: supplierId,
      title: title.text,
      amountCents: appFormatOf(context).parseMinor(amount.text),
      startsOn: startsOn,
      unit: unit,
      every: every,
      repeatCount: timesRead.value,
      endsOn: endsOn,
      description: description.text,
    );
    final content = '${draft.toJson()}';
    if (_sent != null && _sent != content) requestId = newRequestId();
    _sent = content;
    var outcome = BusinessContractOutcome.incomplete;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'save business contract failed',
      requestId: requestId,
      errorText: l10n.refusalBusinessContract,
      action: () async => outcome = await ref
          .read(expenseScheduleCommandProvider)
          .contract(workspaceId: workspaceId, draft: draft, requestId: requestId),
    );
    if (!ok || !context.mounted) return false;
    final refusal = switch (outcome) {
      BusinessContractOutcome.saved => null,
      BusinessContractOutcome.supplierMissing => l10n.scheduleBusinessSupplierMissing,
      BusinessContractOutcome.incomplete => l10n.scheduleMissingFields,
      BusinessContractOutcome.refused => l10n.refusalBusinessContract,
      BusinessContractOutcome.alreadyLive => l10n.refusalBusinessContractLive,
    };
    if (refusal != null) {
      AppSnack.error(context, refusal);
      return false;
    }
    AppSnack.success(context, l10n.scheduleBusinessSaved);
    return true;
  }
}

/// The workspace a schedule is created for: its id, VAT regime and country, as the list read them.
typedef ScheduleTarget = ({String id, String vatRegime, String countryCode});

/// The creation form: what, how much, from when, how often, how long. #5203 PR 3 -- [proposal]: a contract of the
/// business proposed by an approved bill recorded from a debit, its fields filled in. [businessPays]: opened where only
/// the business can be the payer, so nobody is asked who pays.
Future<bool> showCreateExpenseScheduleSheet(
  BuildContext context,
  WidgetRef ref,
  MoneyFormat currency,
  ScheduleTarget workspace, {
  BusinessContractDraft? proposal,
  bool businessPays = false,
}) async {
  final l10n = context.l10n;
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
  final workspaceId = workspace.id;
  // #5203 -- the business pays a contract itself only where its bills are captured: purchases on, managePurchases held
  final mayContract = ref.read(mayCapturePurchasesProvider);
  if (proposal != null && mayContract) draft.propose(proposal);
  draft.payerDecided = businessPays && mayContract;

  Future<bool?> ask() => showTask<bool>(
    context,
    size: TaskSize.standard,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) => SheetShell(
        title: draft.payerDecided ? l10n.recurringCostNew : l10n.scheduleNew,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: HelpDot(
              l10n.helpTopicScheduledExpenses,
              anchor: HelpAnchor.expenseSchedule,
            ),
          ),
          AppTextField(
            key: const ValueKey('schedule-title'),
            controller: draft.title,
            label: l10n.scheduleTitleLabel,
            autofocus: true,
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
          AppTextField(
            controller: draft.description,
            label: l10n.moneyDescriptionLabel,
          ),
          if (mayContract && !draft.payerDecided) ..._payerFields(context, draft, setSheetState),
          // the VAT of a contract of the business is on its supplier's bills
          if (draft.payer == SchedulePayer.person)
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
            forBusiness: draft.payer == SchedulePayer.business,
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
          ..._cadenceFields(context, draft, currency, setSheetState),
        ],
      ),
    ),
  );
  while (true) {
    if (await ask() != true || !context.mounted) return false;
    if (draft.payer == SchedulePayer.person) return draft.create(context, ref, workspaceId, vat);
    if (await draft.contract(context, ref, workspaceId)) return true;
    if (!context.mounted) return false;
    // refused or not reached: the form comes back with everything that was typed
  }
}

/// #5203 -- who pays: the person, who is paid back, or the business, whose supplier's bills are matched.
List<Widget> _payerFields(BuildContext context, _ScheduleDraft draft, StateSetter setSheetState) {
  final l10n = context.l10n;
  return [
    const FormGap(),
    AppDropdownField<SchedulePayer>(
      key: const ValueKey('schedule-payer'),
      value: draft.payer,
      label: l10n.schedulePayerLabel,
      items: [
        (SchedulePayer.person, l10n.schedulePayerPerson),
        (SchedulePayer.business, l10n.schedulePayerBusiness),
      ],
      onChanged: (v) => setSheetState(() => draft.payer = v ?? draft.payer),
    ),
    if (draft.payer == SchedulePayer.business) ...[
      const FormGap.small(),
      Text(
        l10n.scheduleBusinessHint,
        key: const ValueKey('schedule-business-hint'),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  ];
}

/// The cadence half of the form: how often, how many times or until when, then the send.
List<Widget> _cadenceFields(
  BuildContext context,
  _ScheduleDraft draft,
  MoneyFormat currency,
  StateSetter setSheetState,
) {
  final l10n = context.l10n;
  return [
    Row(
      children: [
        Expanded(
          child: AppTextField(
            key: const ValueKey('schedule-every'),
            controller: draft.every,
            focusNode: draft.everyFocus,
            label: l10n.scheduleEveryLabel,
            keyboardType: TextInputType.number,
            error: draft.invalid ? scheduleCadenceProblemText(l10n, draft.everyRead.problem, every: true) : null,
            onChanged: (_) => setSheetState(() {}),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: AppDropdownField<ScheduleUnit>(
            key: const ValueKey('schedule-unit'),
            value: draft.unit,
            label: l10n.scheduleUnitLabel,
            items: [for (final u in ScheduleUnit.values) (u, scheduleUnitText(l10n, u))],
            onChanged: (v) => setSheetState(() => draft.unit = v ?? draft.unit),
          ),
        ),
      ],
    ),
    const SizedBox(height: AppSpacing.md),
    AppTextField(
      key: const ValueKey('schedule-times'),
      controller: draft.times,
      focusNode: draft.timesFocus,
      label: l10n.scheduleTimesLabel,
      keyboardType: TextInputType.number,
      error: draft.invalid ? scheduleCadenceProblemText(l10n, draft.timesRead.problem, every: false) : null,
      onChanged: (_) => setSheetState(() {}),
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
    // #5217 -- what the entries come to: the first due dates and when it stops, before anything is sent
    if (draft.everyRead.value case final every? when draft.timesRead.problem == null)
      ScheduleCadencePreview(
        key: const ValueKey('schedule-preview'),
        startsOn: draft.startsOn,
        unit: draft.unit,
        every: every,
        repeatCount: draft.timesRead.value,
        endsOn: draft.endsOn,
      ),
    // a contract of the business is not sent to the validators
    if (draft.payer == SchedulePayer.person) ...[
      const SizedBox(height: AppSpacing.sm),
      Text(
        l10n.scheduleValidationHint,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
    const SizedBox(height: AppSpacing.md),
    FilledButton(
      key: const ValueKey('schedule-submit'),
      onPressed: () {
        void unread() {
          setSheetState(() => draft.invalid = true);
          draft.focusCadenceProblem();
        }

        // #5217 -- a malformed interval or count keeps the draft open, its reason under its field
        if (!draft.cadenceRead) return unread();
        submitScheduleEntries(
          context,
          starts: draft.starts,
          ends: draft.ends,
          amount: draft.amount.text,
          currency: currency.code,
          onUnread: unread,
        );
      },
      child: Text(l10n.scheduleSubmit),
    ),
  ];
}
