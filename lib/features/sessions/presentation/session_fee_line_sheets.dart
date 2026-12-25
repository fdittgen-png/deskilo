// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two lines a person writes on a proposed statement: an adjustment beside the sessions, and the correction of a session
// confirmed before. A sheet stays open with what was typed when the statement moved on or no answer came.
import 'package:flutter/material.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/session_fee_changes.dart';
import '../domain/session_fee_port.dart';
import '../domain/session_fee_statements.dart';
import '../domain/session_fee_worth.dart';
import 'session_fee_moved.dart';
import 'session_fee_words.dart';
import 'session_fee_worth_changed.dart';

const _label = 'feeLabel';
const _amount = 'feeLineAmount';
const _session = 'feeSession';

/// Asks for an adjustment in [currency]; [teachers] are those it may be about, as (id, name). [write] sends it and answers
/// what to say when it was not done; [moved] is what changed on the statement while the sheet was open.
Future<bool> showFeeAdjustmentSheet(
  BuildContext context, {
  required String currency,
  required List<(String, String)> teachers,
  required Future<String?> Function(FeeLineChange change) write,
  required FeeStatementChanges? Function() moved,
}) {
  final l10n = context.l10n;
  final save = MaterialLocalizations.of(context).saveButtonLabel;
  final format = appFormatOf(context);
  final fields = FormControllers({_label: '', _amount: ''});
  var teacher = '';
  int? minor() => fields.text(_amount).trim().isEmpty
      ? null
      : format.readAmount(fields.text(_amount), currency: currency, allowNegative: true).minor;
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.sessionFeeAddAdjustment,
      submitLabel: save,
      submitKey: const ValueKey('fee-adjust-save'),
      onDispose: fields.dispose,
      validate: () => {
        if (fields.text(_label).trim().isEmpty) _label: l10n.sessionFeeLabelMissing,
        if ((minor() ?? 0) == 0) _amount: l10n.sessionFeeAmountMissing,
      },
      onSubmit: () => write(
        AdjustmentChange(
          label: fields.text(_label).trim(),
          amountMinor: minor()!,
          practitionerId: teacher.isEmpty ? null : teacher,
        ),
      ),
      builder: (context, refresh) => [
        if (moved() case final changes?) ...[FeeMovedBanner(changes: changes, currency: currency), const FormGap()],
        AppTextField(
          key: const ValueKey('fee-adjust-label'),
          controller: fields[_label],
          fieldKey: _label,
          label: l10n.sessionFeeLabel,
          maxLength: feeLabelMaxLength,
          autofocus: true,
        ),
        const FormGap(),
        AppAmountField(
          key: const ValueKey('fee-adjust-amount'),
          controller: fields[_amount],
          fieldKey: _amount,
          label: l10n.sessionFeeAmount,
          helper: l10n.sessionFeeAdjustmentHelper,
          currency: currency,
          allowNegative: true,
          isRequired: true,
        ),
        // with one teacher there is nobody else it can be about
        if (teachers.length > 1) ...[
          const FormGap(),
          AppDropdownField<String>(
            key: const ValueKey('fee-adjust-teacher'),
            label: l10n.sessionFeeTeacher,
            value: teacher,
            items: [('', l10n.sessionFeeSupplierLines), ...teachers],
            itemKey: (id) => ValueKey('fee-adjust-teacher-$id'),
            onChanged: (id) {
              teacher = id ?? '';
              refresh();
            },
          ),
        ],
      ],
    ),
  );
}

/// Asks what a session confirmed before should have been paid; [confirmed] are the sessions it may be, the latest first.
/// [write] and [moved] as for an adjustment. With [taken] the sheet takes over the changed worth of one class, filled in: it
/// answers that change as the statement read last names it, null once it names none.
Future<bool> showFeeCorrectionSheet(
  BuildContext context, {
  required String currency,
  required List<SessionFeeLine> confirmed,
  required Future<String?> Function(FeeLineChange change) write,
  required FeeStatementChanges? Function() moved,
  FeeWorthChange? Function()? taken,
}) {
  final l10n = context.l10n;
  final save = MaterialLocalizations.of(context).saveButtonLabel;
  final format = appFormatOf(context);
  final taking = _TakenWorth(l10n, format, currency, taken);
  final fields = FormControllers({_label: taking.wording, _amount: taking.fee});
  String? line = taking.shown?.lineId;
  int? minor() => fields.text(_amount).trim().isEmpty
      ? null
      : format.readAmount(fields.text(_amount), currency: currency, allowNegative: false).minor;
  String named(SessionFeeLine l) =>
      [feeLineName(l10n, format, l), ?l.practitionerName, format.money(l.feeMinor, currency: currency)].join(' · ');
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.sessionFeeCorrect,
      submitLabel: save,
      submitKey: const ValueKey('fee-correct-save'),
      onDispose: fields.dispose,
      validate: () => {
        if (line == null) _session: l10n.sessionFeeCorrectSessionMissing,
        if (taking.settled)
          _amount: l10n.sessionFeeWorthSettled
        else if (minor() == null)
          _amount: l10n.sessionFeeCorrectFeeMissing,
        if (fields.text(_label).trim().isEmpty) _label: l10n.sessionFeeLabelMissing,
      },
      onSubmit: () async {
        final undone = await write(
          CorrectionChange(
            lineId: line!,
            feeMinor: minor()!,
            label: fields.text(_label).trim(),
            worthMinor: taking.shown?.worthNow,
          ),
        );
        if (undone != null && moved() != null) taking.goOn(fields);
        return undone;
      },
      builder: (context, refresh) => [
        if (moved() case final changes?) ...[FeeMovedBanner(changes: changes, currency: currency), const FormGap()],
        Text(l10n.sessionFeeCorrectHint),
        const FormGap(),
        if (taking.shown case final change?) ...[
          Text(feeWorthClassName(format, change)),
          Text(feeWorthThenNow(l10n, format, change, currency), key: const ValueKey('fee-correct-worth')),
        ] else
          AppDropdownField<String>(
            key: const ValueKey('fee-correct-session'),
            fieldKey: _session,
            label: l10n.sessionFeeCorrectSession,
            value: line,
            items: [for (final l in confirmed) (l.id, named(l))],
            itemKey: (id) => ValueKey('fee-correct-session-$id'),
            onChanged: (id) {
              line = id;
              refresh();
            },
          ),
        const FormGap(),
        AppAmountField(
          key: const ValueKey('fee-correct-amount'),
          controller: fields[_amount],
          fieldKey: _amount,
          label: l10n.sessionFeeCorrectFee,
          currency: currency,
          allowNegative: false,
          isRequired: true,
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('fee-correct-label'),
          controller: fields[_label],
          fieldKey: _label,
          label: l10n.sessionFeeLabel,
          maxLength: feeLabelMaxLength,
        ),
      ],
    ),
  );
}

/// The changed worth a correction sheet takes over: what it is filled in with, and what it goes on with when the worth changed
/// once more. Without one the sheet is filled in by hand.
class _TakenWorth {
  _TakenWorth(this.l10n, this.format, this.currency, this._latest) : shown = _latest?.call();

  final AppLocalizations l10n;
  final AppFormat format;
  final String currency;

  /// The change as the statement read last names it.
  final FeeWorthChange? Function()? _latest;

  /// The change the sheet shows; null when it takes none over.
  FeeWorthChange? shown;

  /// Whether the statement read last names the class no more.
  bool settled = false;

  /// The fee the worth earns, as the field takes it.
  String get fee =>
      shown == null ? '' : amountInputText(shown!.feeNow, currency: currency, locale: format.locale);

  /// What the correction is for.
  String get wording => shown == null
      ? ''
      : l10n.sessionFeeWorthLabel(
          format.money(shown!.worthThen, currency: currency),
          format.money(shown!.worthNow, currency: currency),
        );

  /// Goes on with the worth of now in place of the one that was refused; wording a person wrote stays.
  void goOn(FormControllers fields) {
    if (_latest == null) return;
    final now = _latest();
    settled = now == null;
    if (now == null) return;
    final untouched = fields.text(_label) == wording;
    shown = now;
    if (untouched) fields[_label].text = wording;
    fields[_amount].text = fee;
  }
}
