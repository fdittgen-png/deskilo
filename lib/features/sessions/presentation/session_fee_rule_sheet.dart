// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Setting what a teacher earns under an engagement, changing it, or ending it once a confirmed statement paid with it.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../providers/session_fee_providers.dart';
import 'session_fee_words.dart';

const _amount = 'feeAmount';
const _start = 'feeStart';
const _end = 'feeEnd';

/// The day before or after [day] by [days]: a rule keeps the first day it no longer runs, a person names the last it does.
DateTime? _shifted(DateTime? day, int days) =>
    day == null ? null : DateTime(day.year, day.month, day.day + days);

/// Opens the fee of the engagement [engagementId]: a new one from [from] on, or [rule] to change or end. [services] are
/// those the engagement covers, as (id, name). Answers whether it was saved.
Future<bool> showSessionFeeRuleSheet(
  BuildContext context, {
  required String workspaceId,
  required String engagementId,
  required String practitionerId,
  required String currency,
  required DateTime from,
  required List<(String, String)> services,
  SessionFeeRule? rule,
}) {
  final l10n = context.l10n;
  final format = appFormatOf(context);
  final used = rule?.usedUntil;
  final locked = used != null;
  final fields = FormControllers({
    _amount: rule == null
        ? ''
        : amountInputText(
            rule.amountMinor,
            currency: rule.currency,
            locale: format.locale,
          ),
  });
  final money = rule?.currency ?? currency;
  var basis = rule == null ? FeeBasis.session : rule.basis;
  var service = rule?.serviceId;
  var first = rule?.validFrom ?? from;
  DateTime? firstRead = first;
  var last = _shifted(rule?.validUntil, -1);
  SessionFeeRuleDraft draft() => SessionFeeRuleDraft(
    id: rule?.id,
    engagementId: engagementId,
    serviceId: service,
    basis: basis,
    // a rule that paid keeps its amount as it is, whatever the field shows
    amountMinor: locked
        ? rule!.amountMinor
        : fields.text(_amount).trim().isEmpty
        ? null
        : format
              .readAmount(
                fields.text(_amount),
                currency: money,
                allowNegative: false,
              )
              .minor,
    validFrom: firstRead,
    validUntil: _shifted(last, 1),
  );
  final key = (workspaceId: workspaceId, practitionerId: practitionerId);
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: rule == null
          ? l10n.sessionFeeSet
          : locked
          ? l10n.sessionFeeEnd
          : l10n.sessionFeeChange,
      submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
      submitKey: const ValueKey('fee-rule-save'),
      onDispose: fields.dispose,
      validate: () {
        final held =
            ref.read(sessionFeeRulesProvider(key)).value ??
            const <SessionFeeRule>[]; // empty-ok: an overlap the sheet cannot see is refused by the server
        return switch (feeRuleProblem(draft(), held)) {
          FeeRuleProblem.amount => {_amount: l10n.sessionFeeCorrectFeeMissing},
          FeeRuleProblem.start => {_start: l10n.sessionFeeRuleStart},
          FeeRuleProblem.end => {_end: l10n.sessionFeeRuleEnd},
          FeeRuleProblem.overlap => {_start: l10n.refusalSessionFeeRuleOverlap},
          null => const {},
        };
      },
      onSubmit: () async {
        final outcome = await ref
            .read(sessionFeeCommandsProvider)
            .saveRule(workspaceId, draft());
        refreshFees(ref.invalidate, workspaceId);
        return feeOutcomeText(l10n, outcome);
      },
      builder: (context, refresh) => [
        if (locked) ...[
          Text(
            l10n.sessionFeeEndHint(format.calendarDay(used)),
            key: const ValueKey('fee-rule-used'),
          ),
          const FormGap.small(),
          Text(
            feeRateWords(l10n, format, rule!.amountMinor, money, rule.basis),
          ),
        ] else ...[
          AppChoiceChips<FeeBasis>(
            key: const ValueKey('fee-rule-basis'),
            choices: [
              for (final b in FeeBasis.values)
                AppChoice(
                  value: b,
                  label: feeBasisWord(l10n, b),
                  key: ValueKey('fee-rule-basis-${b.wire}'),
                ),
            ],
            selected: basis,
            onSelected: (b) {
              basis = b;
              refresh();
            },
          ),
          const FormGap(),
          AppAmountField(
            key: const ValueKey('fee-rule-amount'),
            controller: fields[_amount],
            fieldKey: _amount,
            label: l10n.sessionFeeAmount,
            currency: money,
            allowNegative: false,
            isRequired: true,
            autofocus: rule == null,
          ),
          if (services.isNotEmpty) ...[
            const FormGap(),
            AppDropdownField<String>(
              key: const ValueKey('fee-rule-service'),
              label: l10n.sessionFeeService,
              value: service ?? '',
              items: [('', l10n.sessionFeeEveryService), ...services],
              itemKey: (id) => ValueKey('fee-rule-service-$id'),
              onChanged: (id) {
                service = (id ?? '').isEmpty ? null : id;
                refresh();
              },
            ),
          ],
          const FormGap(),
          AppDateField(
            key: const ValueKey('fee-rule-from'),
            fieldKey: _start,
            label: l10n.sessionFeeFirstDay,
            value: first,
            isRequired: true,
            onChanged: (read) {
              firstRead = read.date;
              if (read.date case final day?) first = day;
              refresh();
            },
          ),
        ],
        const FormGap(),
        AppDateField(
          key: const ValueKey('fee-rule-until'),
          fieldKey: _end,
          label: l10n.sessionFeeLastDay,
          helper: l10n.sessionFeeLastDayHint,
          value: last,
          onChanged: (read) {
            last = read.date;
            refresh();
          },
        ),
      ],
    ),
  );
}
