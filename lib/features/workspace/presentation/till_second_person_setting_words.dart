// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of the settings of the till's cash: the largest paid-out, and when a second person approves a refund or a
// cash difference. Read by `settings_labels.dart` and, for the choices, by `setting_value_text.dart`.
import '../../../l10n/app_localizations.dart';

/// The name of the till cash setting [key], else what [rest] says of it.
String tillCashSettingLabel(
  AppLocalizations l10n,
  String key,
  String Function(AppLocalizations, String) rest,
) => switch (key) {
  'bank.card_days_offered' => l10n.settingLabelBankCardDaysOffered,
  'bank.payout_fee_percent' => l10n.settingLabelBankPayoutFeePercent,
  'bank.card_days_unpaid' => l10n.settingLabelBankCardDaysUnpaid,
  'bank.meal_voucher_days_unpaid' => l10n.settingLabelBankMealVoucherDaysUnpaid,
  'counter.meal_vouchers' => l10n.settingLabelCounterMealVouchers,
  'counter.paid_out_limit_minor' => l10n.settingLabelCounterPaidOutLimit,
  'counter.refund_second_person' => l10n.settingLabelCounterRefundSecondPerson,
  'counter.refund_second_person_limit_minor' => l10n.settingLabelCounterRefundSecondPersonLimit,
  'counter.difference_second_person' => l10n.settingLabelCounterDifferenceSecondPerson,
  'counter.difference_second_person_limit_minor' => l10n.settingLabelCounterDifferenceSecondPersonLimit,
  'kpi.few_days' => l10n.settingLabelKpiFewDays,
  'security.till_approval_minutes' => l10n.settingLabelSecurityTillApprovalMinutes,
  _ => rest(l10n, key),
};

/// What the till cash setting [key] does, else what [rest] says of it.
String? tillCashSettingHint(
  AppLocalizations l10n,
  String key,
  String? Function(AppLocalizations, String) rest,
) => switch (key) {
  'bank.card_days_offered' => l10n.settingHintBankCardDaysOffered,
  'bank.payout_fee_percent' => l10n.settingHintBankPayoutFeePercent,
  'bank.card_days_unpaid' => l10n.settingHintBankCardDaysUnpaid,
  'bank.meal_voucher_days_unpaid' => l10n.settingHintBankMealVoucherDaysUnpaid,
  'counter.meal_vouchers' => l10n.settingHintCounterMealVouchers,
  'counter.paid_out_limit_minor' => l10n.settingHintCounterPaidOutLimit,
  'counter.refund_second_person' => l10n.settingHintCounterRefundSecondPerson,
  'counter.refund_second_person_limit_minor' => l10n.settingHintCounterRefundSecondPersonLimit,
  'counter.difference_second_person' => l10n.settingHintCounterDifferenceSecondPerson,
  'counter.difference_second_person_limit_minor' => l10n.settingHintCounterDifferenceSecondPersonLimit,
  'kpi.few_days' => l10n.settingHintKpiFewDays,
  'security.till_approval_minutes' => l10n.settingHintSecurityTillApprovalMinutes,
  _ => rest(l10n, key),
};

/// The name of the choice [value] of when a second person is asked for; null when [key] is not one of the two settings
/// or the value is one this app does not name.
String? tillSecondPersonChoiceLabel(AppLocalizations l10n, String key, String value) => switch ((key, value)) {
  ('counter.refund_second_person' || 'counter.difference_second_person', 'off') => l10n.settingChoiceCalendarAskBeforeNever,
  ('counter.refund_second_person' || 'counter.difference_second_person', 'always') => l10n.settingChoiceCalendarAskBeforeAlways,
  ('counter.refund_second_person' || 'counter.difference_second_person', 'above') => l10n.settingChoiceCounterSecondPersonAbove,
  _ => null,
};
