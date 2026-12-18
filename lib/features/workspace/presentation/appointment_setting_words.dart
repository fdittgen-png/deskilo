// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- the words of the appointments' settings (the step between free times, the time kept free before and after,
// how long a time is held while its deposit is paid, the deposit's share of the price, and how a kept deposit is treated), read by
// `settings_labels.dart`: a key that is not an appointment's goes on to [rest].
import '../../../l10n/app_localizations.dart';

/// The name of the appointment setting [key], else what [rest] says of it.
String appointmentSettingLabel(
  AppLocalizations l10n,
  String key,
  String Function(AppLocalizations, String) rest,
) => switch (key) {
  'sessions.appointment_step_minutes' => l10n.settingLabelSessionsAppointmentStepMinutes,
  'sessions.appointment_buffer_before_minutes' => l10n.settingLabelSessionsAppointmentBufferBeforeMinutes,
  'sessions.appointment_buffer_after_minutes' => l10n.settingLabelSessionsAppointmentBufferAfterMinutes,
  'sessions.appointment_hold_minutes' => l10n.settingLabelSessionsAppointmentHoldMinutes,
  'sessions.appointment_deposit_percent' => l10n.settingLabelSessionsAppointmentDepositPercent,
  'sessions.appointment_max_unpaid_deposits' => l10n.settingLabelSessionsAppointmentMaxUnpaidDeposits,
  'sessions.kept_deposit_treatment' => l10n.settingLabelSessionsKeptDepositTreatment,
  _ => rest(l10n, key),
};

/// The hint of the appointment setting [key], else what [rest] says of it.
String? appointmentSettingHint(
  AppLocalizations l10n,
  String key,
  String? Function(AppLocalizations, String) rest,
) => switch (key) {
  'sessions.appointment_step_minutes' => l10n.settingHintSessionsAppointmentStepMinutes,
  'sessions.appointment_buffer_before_minutes' => l10n.settingHintSessionsAppointmentBufferBeforeMinutes,
  'sessions.appointment_buffer_after_minutes' => l10n.settingHintSessionsAppointmentBufferAfterMinutes,
  'sessions.appointment_hold_minutes' => l10n.settingHintSessionsAppointmentHoldMinutes,
  'sessions.appointment_deposit_percent' => l10n.settingHintSessionsAppointmentDepositPercent,
  'sessions.appointment_max_unpaid_deposits' => l10n.settingHintSessionsAppointmentMaxUnpaidDeposits,
  'sessions.kept_deposit_treatment' => l10n.settingHintSessionsKeptDepositTreatment,
  _ => rest(l10n, key),
};
