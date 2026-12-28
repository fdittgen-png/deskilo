// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of the two settings of how many businesses a server takes. Read by `settings_labels.dart` and, for the choices,
// by `setting_value_text.dart`; they are changed on the operator's Diagnostics page.
import '../../../l10n/app_localizations.dart';

/// The name of the server's setting [key], else what [rest] says of it.
String serverRoomSettingLabel(AppLocalizations l10n, String key, String Function(AppLocalizations, String) rest) => switch (key) {
  'instance.max_businesses' => l10n.settingLabelInstanceMaxBusinesses,
  'instance.new_businesses' => l10n.settingLabelInstanceNewBusinesses,
  _ => rest(l10n, key),
};

/// What the server's setting [key] decides, else what [rest] says of it.
String? serverRoomSettingHint(AppLocalizations l10n, String key, String? Function(AppLocalizations, String) rest) => switch (key) {
  'instance.max_businesses' => l10n.settingHintInstanceMaxBusinesses,
  'instance.new_businesses' => l10n.settingHintInstanceNewBusinesses,
  _ => rest(l10n, key),
};
