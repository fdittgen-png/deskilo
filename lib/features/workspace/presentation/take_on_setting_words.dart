// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of the settings of the files a business brings from another system: how many lines one may have, how
// large it may be, and how long its values are kept. Read by `settings_labels.dart`.
import '../../../l10n/app_localizations.dart';

/// The name of the setting [key] of the files from another system, else what [rest] says of it.
String takeOnSettingLabel(
  AppLocalizations l10n,
  String key,
  String Function(AppLocalizations, String) rest,
) => switch (key) {
  'take_on.max_rows' => l10n.settingLabelTakeOnMaxRows,
  'take_on.max_bytes' => l10n.settingLabelTakeOnMaxBytes,
  'take_on.keep_days' => l10n.settingLabelTakeOnKeepDays,
  'project.member_time_review' => l10n.settingLabelProjectMemberTimeReview,
  _ => rest(l10n, key),
};

/// What the setting [key] of the files from another system does, else what [rest] says of it.
String? takeOnSettingHint(
  AppLocalizations l10n,
  String key,
  String? Function(AppLocalizations, String) rest,
) => switch (key) {
  'take_on.max_rows' => l10n.settingHintTakeOnMaxRows,
  'take_on.max_bytes' => l10n.settingHintTakeOnMaxBytes,
  'take_on.keep_days' => l10n.settingHintTakeOnKeepDays,
  'project.member_time_review' => l10n.settingHintProjectMemberTimeReview,
  _ => rest(l10n, key),
};

/// The everyday words that lead the search to the setting [key] of the files from another system or of the forms on the
/// shared tablet, else null.
String? takeOnSettingWords(AppLocalizations l10n, String key) => switch (key) {
  'take_on.keep_days' => l10n.searchWordsSettingTakeOnKeepDays,
  'take_on.max_rows' => l10n.searchWordsSettingTakeOnMaxRows,
  'take_on.max_bytes' => l10n.searchWordsSettingTakeOnMaxBytes,
  'kiosk.form_quiet_seconds' || 'kiosk.form_answer_seconds' => l10n.searchWordsSettingKioskFormPatience,
  _ => null,
};
