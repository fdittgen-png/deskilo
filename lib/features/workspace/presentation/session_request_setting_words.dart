// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of the settings of the classes joined on request: the business's way to join, when requests close, how long
// a request's message may be, who decides, and what accepting does when the class is full. Read by
// `appointment_setting_words.dart` (so by `settings_labels.dart`) and by `setting_value_text.dart` for the choices; a
// key that is not one of them goes on to the words of the room reservations, then to the next reader.
import '../../../l10n/app_localizations.dart';
import 'session_room_setting_words.dart';

/// The name of the class-request setting [key], else what [rest] says of it.
String sessionRequestSettingLabel(
  AppLocalizations l10n,
  String key,
  String Function(AppLocalizations, String) rest,
) => switch (key) {
  'sessions.join_mode' => l10n.settingLabelSessionsJoinMode,
  'sessions.request_close_hours' => l10n.settingLabelSessionsRequestCloseHours,
  'sessions.request_message_max' => l10n.settingLabelSessionsRequestMessageMax,
  'sessions.request_deciders' => l10n.settingLabelSessionsRequestDeciders,
  'sessions.request_when_full' => l10n.settingLabelSessionsRequestWhenFull,
  _ => sessionRoomSettingLabel(l10n, key, rest),
};

/// The hint of the class-request setting [key], else what [rest] says of it.
String? sessionRequestSettingHint(
  AppLocalizations l10n,
  String key,
  String? Function(AppLocalizations, String) rest,
) => switch (key) {
  'sessions.join_mode' => l10n.settingHintSessionsJoinMode,
  'sessions.request_close_hours' => l10n.settingHintSessionsRequestCloseHours,
  'sessions.request_message_max' => l10n.settingHintSessionsRequestMessageMax,
  'sessions.request_deciders' => l10n.settingHintSessionsRequestDeciders,
  'sessions.request_when_full' => l10n.settingHintSessionsRequestWhenFull,
  _ => sessionRoomSettingHint(l10n, key, rest),
};

/// The name of the choice [value] of the class-request setting [key]; null when [key] is not one of them or the value
/// is one this app does not name.
String? sessionRequestChoiceLabel(AppLocalizations l10n, String key, String value) => switch ((key, value)) {
  ('sessions.join_mode', 'direct') => l10n.settingChoiceSessionsJoinModeDirect,
  ('sessions.join_mode', 'request') => l10n.settingChoiceSessionsJoinModeRequest,
  ('sessions.request_deciders', 'staff') => l10n.settingChoiceSessionsRequestDecidersStaff,
  ('sessions.request_deciders', 'staff_and_practitioner') => l10n.settingChoiceSessionsRequestDecidersStaffAndPractitioner,
  ('sessions.request_when_full', 'refuse') => l10n.settingChoiceSessionsRequestWhenFullRefuse,
  ('sessions.request_when_full', 'waiting') => l10n.settingChoiceSessionsRequestWhenFullWaiting,
  _ => null,
};
