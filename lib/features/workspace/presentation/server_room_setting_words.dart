// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of the settings of a server: how many businesses it takes, and the connections of its businesses with those on
// other servers. Read by `settings_labels.dart` and, for the choices,
// by `setting_value_text.dart`; they are changed on the operator's Diagnostics page.
import '../../../l10n/app_localizations.dart';

/// The name of the server's setting [key], else what [rest] says of it.
String serverRoomSettingLabel(AppLocalizations l10n, String key, String Function(AppLocalizations, String) rest) => switch (key) {
  'instance.max_businesses' => l10n.settingLabelInstanceMaxBusinesses,
  'instance.new_businesses' => l10n.settingLabelInstanceNewBusinesses,
  'instance.linked_servers' => l10n.settingLabelInstanceLinkedServers,
  'instance.link_invitation_days' => l10n.settingLabelInstanceLinkInvitationDays,
  'instance.link_tell_after_days' => l10n.settingLabelInstanceLinkTellAfterDays,
  'instance.move_rest_minutes' => l10n.settingLabelInstanceMoveRestMinutes,
  'instance.old_records_days' => l10n.settingLabelInstanceOldRecordsDays,
  _ => rest(l10n, key),
};

/// What the server's setting [key] decides, else what [rest] says of it.
String? serverRoomSettingHint(AppLocalizations l10n, String key, String? Function(AppLocalizations, String) rest) => switch (key) {
  'instance.max_businesses' => l10n.settingHintInstanceMaxBusinesses,
  'instance.new_businesses' => l10n.settingHintInstanceNewBusinesses,
  'instance.linked_servers' => l10n.settingHintInstanceLinkedServers,
  'instance.link_invitation_days' => l10n.settingHintInstanceLinkInvitationDays,
  'instance.link_tell_after_days' => l10n.settingHintInstanceLinkTellAfterDays,
  'instance.move_rest_minutes' => l10n.settingHintInstanceMoveRestMinutes,
  'instance.old_records_days' => l10n.settingHintInstanceOldRecordsDays,
  _ => rest(l10n, key),
};

/// The everyday words that lead to the server's setting [key], else what [rest] says of it.
String? serverRoomSettingWords(AppLocalizations l10n, String key, String? Function(AppLocalizations, String) rest) => switch (key) {
  'instance.max_businesses' || 'instance.new_businesses' => l10n.searchWordsSettingInstanceBusinesses,
  'instance.move_rest_minutes' => l10n.searchWordsSettingInstanceMoveRest,
  'instance.old_records_days' => l10n.searchWordsSettingInstanceOldRecords,
  'instance.linked_servers' || 'instance.link_invitation_days' || 'instance.link_tell_after_days' => l10n.searchWordsSettingInstanceLinks,
  _ => rest(l10n, key),
};
