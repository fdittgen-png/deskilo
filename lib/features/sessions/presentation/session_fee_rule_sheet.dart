// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Setting what a teacher earns under an engagement, changing it, or ending it once a confirmed statement paid with it.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../providers/session_fee_providers.dart';
import 'session_fee_on_confirm_field.dart';
import 'session_fee_words.dart';

const _amount = 'feeAmount';
const _start = 'feeStart';
const _end = 'feeEnd';
const _share = 'feeShare';

/// The day before or after [day] by [days]: a rule keeps the first day it no longer runs, a person names the last it does.
DateTime? _shifted(DateTime? day, int days) => day == null ? null : DateTime(day.year, day.month, day.day + days);

/// The engagement a fee is for, and what a new fee starts from.
class FeeRuleTarget {
  const FeeRuleTarget({
    required this.workspaceId,
    required this.engagementId,
    required this.practitionerId,
    required this.currency,
    required this.from,
    required this.services,
    this.supplierId,
  });

  final String workspaceId;

  /// The supplier of the engagement, whose bills the sheet asks about; null when the reader is not told.
  final String? supplierId;
  final String engagementId;
  final String practitionerId;
  final String currency;

  /// The first day of a new fee.
  final DateTime from;

  /// The services the engagement covers, as (id, name).
  final List<(String, String)> services;
}

/// Opens a new fee for [target], or [rule] to change or end. Answers whether it was saved.
Future<bool> showSessionFeeRuleSheet(BuildContext context, FeeRuleTarget target, {SessionFeeRule? rule}) {
  final l10n = context.l10n;
  final save = MaterialLocalizations.of(context).saveButtonLabel;
  final edit = _FeeRuleEdit(l10n, appFormatOf(context), target, rule);
  final key = (workspaceId: target.workspaceId, practitionerId: target.practitionerId);
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: rule == null
          ? l10n.sessionFeeSet
          : edit.locked
          ? l10n.sessionFeeEnd
          : l10n.sessionFeeChange,
      submitLabel: save,
      submitKey: const ValueKey('fee-rule-save'),
      onDispose: edit.fields.dispose,
      validate: () => edit.problems(
        ref.read(sessionFeeRulesProvider(key)).value ??
            const [], // empty-ok: an overlap the sheet cannot see is refused by the server
      ),
      onSubmit: () async {
        final read = switch (target.supplierId) {
          final supplier? => ref.read(feeOnConfirmProvider((workspaceId: target.workspaceId, supplierId: supplier))).settled,
          null => null,
        };
        final outcome = await ref
            .read(sessionFeeCommandsProvider)
            .saveRule(target.workspaceId, edit.draft(onConfirm: edit.onConfirm.toSave(read)));
        refreshFees(ref.invalidate, target.workspaceId);
        return feeOutcomeText(l10n, outcome);
      },
      builder: (context, refresh) => [
        if (edit.locked) ...edit.paid() else ...edit.open(refresh),
        const FormGap(),
        edit.lastDay(refresh),
        if (target.supplierId case final supplier?) ...[
          const FormGap(),
          FeeOnConfirmField(
            key: const ValueKey('fee-rule-on-confirm'),
            workspaceId: target.workspaceId,
            supplierId: supplier,
            edit: edit.onConfirm,
            onChanged: refresh,
          ),
        ],
      ],
    ),
  );
}

/// What the sheet holds while it is open, and its fields.
class _FeeRuleEdit {
  _FeeRuleEdit(this.l10n, this.format, this.target, this.rule)
    : fields = FormControllers({
        // the amount of a share is none, and never shown
        _amount: rule == null || rule.basis == FeeBasis.share
            ? ''
            : amountInputText(rule.amountMinor, currency: rule.currency, locale: format.locale),
        _share: rule?.sharePoints == null ? '' : format.number(rule!.sharePoints! / 100),
      }),
      basis = rule == null ? FeeBasis.session : rule.basis,
      service = rule?.serviceId,
      first = rule?.validFrom ?? target.from,
      firstRead = rule?.validFrom ?? target.from,
      last = _shifted(rule?.validUntil, -1);

  final AppLocalizations l10n;
  final AppFormat format;
  final FeeRuleTarget target;
  final SessionFeeRule? rule;
  final FormControllers fields;
  FeeBasis? basis;
  String? service;

  /// The first day shown, and the one read from the field: null while what is typed is no day.
  DateTime first;
  DateTime? firstRead;
  DateTime? last;

  /// The choice about the bills of the supplier.
  late final onConfirm = FeeOnConfirmEdit(proposes: !locked);

  /// Whether a confirmed statement paid with the rule, which leaves its end alone to change.
  bool get locked => rule?.usedUntil != null;

  String get currency => rule?.currency ?? target.currency;

  /// The services to choose from: the one the rule names stays, though the engagement no longer covers it.
  List<(String, String)> get _services => [
    ...target.services,
    if (rule case SessionFeeRule(serviceId: final id?, serviceName: final name))
      if (!target.services.any((s) => s.$1 == id)) (id, name ?? ''),
  ];

  /// The amount typed; null when there is none.
  int? get _typed {
    final raw = fields.text(_amount);
    if (raw.trim().isEmpty) return null;
    return format.readAmount(raw, currency: currency, allowNegative: false).minor;
  }

  /// The rule as the sheet says it, with what is kept about the bills of the supplier.
  SessionFeeRuleDraft draft({FeeOnConfirm? onConfirm}) => SessionFeeRuleDraft(
    id: rule?.id,
    engagementId: target.engagementId,
    serviceId: service,
    basis: basis,
    // a rule that paid keeps its amount as it is, whatever the field shows
    amountMinor: locked ? rule!.amountMinor : _typed,
    sharePoints: locked ? rule!.sharePoints : feeSharePointsOf(fields.text(_share)),
    validFrom: firstRead,
    validUntil: _shifted(last, 1),
    onConfirm: onConfirm,
  );

  /// What keeps the rule from being saved beside those [held], by field.
  Map<String, String> problems(List<SessionFeeRule> held) => switch (feeRuleProblem(draft(), held)) {
    FeeRuleProblem.amount => {_amount: l10n.sessionFeeCorrectFeeMissing},
    FeeRuleProblem.share => {_share: l10n.sessionFeeShareMissing},
    FeeRuleProblem.start => {_start: l10n.sessionFeeRuleStart},
    FeeRuleProblem.end => {_end: l10n.sessionFeeRuleEnd},
    FeeRuleProblem.overlap => {_start: l10n.refusalSessionFeeRuleOverlap},
    null => const {},
  };

  /// What a rule that paid says instead of its fields.
  List<Widget> paid() => [
    Text(l10n.sessionFeeEndHint(format.calendarDay(rule!.usedUntil!)), key: const ValueKey('fee-rule-used')),
    const FormGap.small(),
    Text(feeRateWords(l10n, format, rule!.amountMinor, currency, rule!.basis, sharePoints: rule!.sharePoints)),
  ];

  /// The fields of a rule that paid nothing yet.
  List<Widget> open(VoidCallback refresh) => [
    AppChoiceChips<FeeBasis>(
      key: const ValueKey('fee-rule-basis'),
      choices: [
        for (final b in FeeBasis.values)
          AppChoice(value: b, label: feeBasisWord(l10n, b), key: ValueKey('fee-rule-basis-${b.wire}')),
      ],
      selected: basis,
      onSelected: (b) {
        basis = b;
        refresh();
      },
    ),
    const FormGap(),
    if (basis == FeeBasis.share)
      ..._shareField(refresh)
    else
      AppAmountField(
        key: const ValueKey('fee-rule-amount'),
        controller: fields[_amount],
        fieldKey: _amount,
        label: l10n.sessionFeeAmount,
        currency: currency,
        allowNegative: false,
        isRequired: true,
        autofocus: rule == null,
      ),
    if (_services.isNotEmpty) ...[
      const FormGap(),
      AppDropdownField<String>(
        key: const ValueKey('fee-rule-service'),
        label: l10n.houseKindService,
        value: service ?? '',
        items: [('', l10n.sessionFeeEveryService), ..._services],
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
      label: l10n.sessionTimetableFrom,
      value: first,
      isRequired: true,
      onChanged: (read) {
        firstRead = read.date;
        first = read.date ?? first;
        refresh();
      },
    ),
  ];

  /// The share, with a class of 100 worked out at what is typed (at 60 % until something is), and what the teacher will read.
  List<Widget> _shareField(VoidCallback refresh) {
    final share = feeSharePointsOf(fields.text(_share)) ?? 6000;
    final worth = format.readAmount('100', currency: currency, allowNegative: false).minor!;
    return [
      AppTextField(
        key: const ValueKey('fee-rule-share'),
        controller: fields[_share],
        fieldKey: _share,
        label: l10n.sessionFeeShareField,
        helper: l10n.sessionFeeShareHelper(
          format.money(worth, currency: currency),
          feeShareText(format, share),
          format.money(feeShareOf(worth, share), currency: currency),
        ),
        suffixText: '%',
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
        onChanged: (_) => refresh(),
      ),
      const FormGap.small(),
      Text(l10n.sessionFeeShareRead, key: const ValueKey('fee-rule-share-read')),
    ];
  }

  /// The last day of the rule; empty while it runs on.
  Widget lastDay(VoidCallback refresh) => AppDateField(
    key: const ValueKey('fee-rule-until'),
    fieldKey: _end,
    label: l10n.bookPeriodsTo,
    helper: l10n.sessionFeeLastDayHint,
    value: last,
    onChanged: (read) {
      last = read.date;
      refresh();
    },
  );
}
