// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of the setting that says what a business does first (`business.first_goal`). Read by
// `calendar_setting_words.dart` on the way of the settings' words and, for the choices, by `setting_value_text.dart`.
import '../../../l10n/app_localizations.dart';
import '../domain/setup_first_goal.dart';
import 'setup_step_words.dart';

/// The setting that holds the owner's choice of the first goal.
const setupGoalSettingKey = 'business.first_goal';

/// The name of the setting [key] when it is the first goal, else what [rest] says of it.
String setupGoalSettingLabel(AppLocalizations l10n, String key, String Function(AppLocalizations, String) rest) =>
    key == setupGoalSettingKey ? l10n.settingLabelBusinessFirstGoal : rest(l10n, key);

/// The hint of the setting [key] when it is the first goal, else what [rest] says of it.
String? setupGoalSettingHint(AppLocalizations l10n, String key, String? Function(AppLocalizations, String) rest) =>
    key == setupGoalSettingKey ? l10n.settingHintBusinessFirstGoal : rest(l10n, key);

/// The name of the choice [value] of the first goal; null when [key] is another setting or this app does not know the goal.
String? setupGoalChoiceLabel(AppLocalizations l10n, String key, String value) => switch ((key, value)) {
  (setupGoalSettingKey, '') => l10n.settingChoiceBusinessFirstGoalSuggested,
  (setupGoalSettingKey, 'none') => l10n.settingChoiceBusinessFirstGoalNone,
  (setupGoalSettingKey, final code) => switch (SetupGoal.fromCode(code)) {
    final goal? => setupGoalName(l10n, goal),
    null => null,
  },
  _ => null,
};
