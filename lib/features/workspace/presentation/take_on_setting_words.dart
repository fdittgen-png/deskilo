// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of the settings of the files a business brings from another system: how many lines one may have, and how
// long its values are kept. Read by `settings_labels.dart`.
import '../../../l10n/app_localizations.dart';

/// The name of the setting [key] of the files from another system, else what [rest] says of it.
String takeOnSettingLabel(
  AppLocalizations l10n,
  String key,
  String Function(AppLocalizations, String) rest,
) => switch (key) {
  'take_on.max_rows' => l10n.settingLabelTakeOnMaxRows,
  'take_on.keep_days' => l10n.settingLabelTakeOnKeepDays,
  _ => rest(l10n, key),
};

/// What the setting [key] of the files from another system does, else what [rest] says of it.
String? takeOnSettingHint(
  AppLocalizations l10n,
  String key,
  String? Function(AppLocalizations, String) rest,
) => switch (key) {
  'take_on.max_rows' => l10n.settingHintTakeOnMaxRows,
  'take_on.keep_days' => l10n.settingHintTakeOnKeepDays,
  _ => rest(l10n, key),
};
