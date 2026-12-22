// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The tax reference editor's form of a `withdrawal_period` row: the days, and who confirmed the row and when.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';

/// The form's switch: a class of a fixed date bought singly is left out.
const datedClassSwitch = 'dated_class_excepted';

/// The fields of the form in the order it shows them, with their labels.
List<({String key, String label})> withdrawalFieldsOf(AppLocalizations l10n) => [
  (key: 'withdrawal_days', label: l10n.taxRefWithdrawalDays),
  (key: 'confirmed_by', label: l10n.taxRefConfirmedBy),
  (key: 'confirmed_on', label: l10n.taxRefConfirmedOn),
];

/// The texts of the form. A new version is confirmed anew: who and when are copied only to be read and replaced.
Map<String, String> withdrawalTexts(TaxValue? v) => {
  'withdrawal_days': v is WithdrawalPeriodValue ? '${v.days}' : '',
  'confirmed_by': v is WithdrawalPeriodValue ? v.confirmedBy : '',
  'confirmed_on': v is WithdrawalPeriodValue ? v.confirmedOn : '',
};

/// The refusals of the form: whole days from 1 to 999, a name and a day.
FieldErrors withdrawalFieldErrors(AppLocalizations l10n, FormControllers fields) => {
  if (!RegExp(r'^[1-9]\d{0,2}$').hasMatch(fields.text('withdrawal_days').trim())) 'withdrawal_days': l10n.taxRefInvalidNumber,
  if (fields.text('confirmed_by').trim().isEmpty) 'confirmed_by': l10n.taxRefWithdrawalNoName,
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(fields.text('confirmed_on').trim())) 'confirmed_on': l10n.taxRefInvalidDate,
};

/// The value the form stands for.
WithdrawalPeriodValue withdrawalValueOf(FormControllers fields, Map<String, bool> flag) => WithdrawalPeriodValue(
  days: int.tryParse(fields.text('withdrawal_days').trim()) ?? 0,
  datedClassExcepted: flag[datedClassSwitch]!,
  confirmedBy: fields.text('confirmed_by').trim(),
  confirmedOn: fields.text('confirmed_on').trim(),
);
