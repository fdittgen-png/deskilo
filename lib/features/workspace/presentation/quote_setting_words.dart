// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4291, #4996 -- the words of the quotes' settings (how long a quote stays valid, the step of the line numbers of
// quotes and orders), read by `settings_labels.dart`: a key that is not a quote's goes on to [rest].
import '../../../l10n/app_localizations.dart';

// the settings chain reads the client records' words through this file too
export 'client_record_setting_words.dart';

/// The name of the quote setting [key], else what [rest] says of it.
String quoteSettingLabel(
  AppLocalizations l10n,
  String key,
  String Function(AppLocalizations, String) rest,
) => switch (key) {
  'quotes.default_validity_days' => l10n.settingLabelQuoteDefaultValidity,
  'quotes.max_validity_days' => l10n.settingLabelQuoteMaxValidity,
  'quotes.line_number_step' => l10n.settingLabelQuoteLineNumberStep,
  _ => rest(l10n, key),
};

/// The hint of the quote setting [key], else what [rest] says of it.
String? quoteSettingHint(
  AppLocalizations l10n,
  String key,
  String? Function(AppLocalizations, String) rest,
) => switch (key) {
  'quotes.default_validity_days' => l10n.settingHintQuoteDefaultValidity,
  'quotes.max_validity_days' => l10n.settingHintQuoteMaxValidity,
  'quotes.line_number_step' => l10n.settingHintQuoteLineNumberStep,
  _ => rest(l10n, key),
};
