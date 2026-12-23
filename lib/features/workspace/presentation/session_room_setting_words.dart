// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of the settings of the room reservations: whether a room is open to a practitioner's own work and when, how
// far ahead, the notice, the shortest and longest time, cancelling and approval, how a room hired is invoiced, and how the fees of freelance teachers are stated. Read by
// `session_request_setting_words.dart` (so by `settings_labels.dart`) and by `setting_value_text.dart` for the
// choices; a key that is not one of them goes on to the next reader.
import '../../../l10n/app_localizations.dart';

/// The name of the room reservation setting [key], else what [rest] says of it.
String sessionRoomSettingLabel(
  AppLocalizations l10n,
  String key,
  String Function(AppLocalizations, String) rest,
) => switch (key) {
  'sessions.room_reserve_own_work' => l10n.settingLabelSessionsRoomReserveOwnWork,
  'sessions.room_reserve_from_minute' => l10n.settingLabelSessionsRoomReserveFromMinute,
  'sessions.room_reserve_until_minute' => l10n.settingLabelSessionsRoomReserveUntilMinute,
  'sessions.room_reserve_ahead_days' => l10n.settingLabelSessionsRoomReserveAheadDays,
  'sessions.room_reserve_notice_minutes' => l10n.settingLabelSessionsRoomReserveNoticeMinutes,
  'sessions.room_reserve_min_minutes' => l10n.settingLabelSessionsRoomReserveMinMinutes,
  'sessions.room_reserve_max_minutes' => l10n.settingLabelSessionsRoomReserveMaxMinutes,
  'sessions.room_reserve_cancel_hours' => l10n.settingLabelSessionsRoomReserveCancelHours,
  'sessions.room_reserve_approval' => l10n.settingLabelSessionsRoomReserveApproval,
  'sessions.room_hire_invoicing' => l10n.settingLabelSessionsRoomHireInvoicing,
  'sessions.room_hire_late_share' => l10n.settingLabelSessionsRoomHireLateShare,
  'sessions.room_hire_service' => l10n.settingLabelSessionsRoomHireService,
  'sessions.max_leaders' => l10n.settingLabelSessionsMaxLeaders,
  'sessions.fee_period' => l10n.settingLabelSessionsFeePeriod,
  'sessions.fee_on_confirm' => l10n.settingLabelSessionsFeeOnConfirm,
  _ => rest(l10n, key),
};

/// The hint of the room reservation setting [key], else what [rest] says of it.
String? sessionRoomSettingHint(
  AppLocalizations l10n,
  String key,
  String? Function(AppLocalizations, String) rest,
) => switch (key) {
  'sessions.room_reserve_own_work' => l10n.settingHintSessionsRoomReserveOwnWork,
  'sessions.room_reserve_from_minute' => l10n.settingHintSessionsRoomReserveFromMinute,
  'sessions.room_reserve_until_minute' => l10n.settingHintSessionsRoomReserveUntilMinute,
  'sessions.room_reserve_ahead_days' => l10n.settingHintSessionsRoomReserveAheadDays,
  'sessions.room_reserve_notice_minutes' => l10n.settingHintSessionsRoomReserveNoticeMinutes,
  'sessions.room_reserve_min_minutes' => l10n.settingHintSessionsRoomReserveMinMinutes,
  'sessions.room_reserve_max_minutes' => l10n.settingHintSessionsRoomReserveMaxMinutes,
  'sessions.room_reserve_cancel_hours' => l10n.settingHintSessionsRoomReserveCancelHours,
  'sessions.room_reserve_approval' => l10n.settingHintSessionsRoomReserveApproval,
  'sessions.room_hire_invoicing' => l10n.settingHintSessionsRoomHireInvoicing,
  'sessions.room_hire_late_share' => l10n.settingHintSessionsRoomHireLateShare,
  'sessions.room_hire_service' => l10n.settingHintSessionsRoomHireService,
  'sessions.max_leaders' => l10n.settingHintSessionsMaxLeaders,
  'sessions.fee_period' => l10n.settingHintSessionsFeePeriod,
  'sessions.fee_on_confirm' => l10n.settingHintSessionsFeeOnConfirm,
  _ => rest(l10n, key),
};

/// The name of the choice [value] of the room reservation setting [key]; null when [key] is not one of them or the
/// value is one this app does not name.
String? sessionRoomChoiceLabel(AppLocalizations l10n, String key, String value) => switch ((key, value)) {
  ('sessions.room_reserve_approval', 'none') => l10n.settingChoiceSessionsRoomReserveApprovalNone,
  ('sessions.room_reserve_approval', 'own_work') => l10n.settingChoiceSessionsRoomReserveApprovalOwnWork,
  ('sessions.room_reserve_approval', 'always') => l10n.settingChoiceSessionsRoomReserveApprovalAlways,
  ('sessions.room_hire_invoicing', 'reservation') => l10n.settingChoiceSessionsRoomHireInvoicingReservation,
  ('sessions.room_hire_invoicing', 'month') => l10n.settingChoiceSessionsRoomHireInvoicingMonth,
  ('sessions.fee_period', 'month') => l10n.settingChoiceSessionsFeePeriodMonth,
  ('sessions.fee_on_confirm', 'generate') => l10n.settingChoiceSessionsFeeOnConfirmGenerate,
  ('sessions.fee_on_confirm', 'await') => l10n.settingChoiceSessionsFeeOnConfirmAwait,
  _ => null,
};
