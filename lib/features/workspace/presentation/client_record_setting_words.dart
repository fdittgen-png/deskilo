// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4182 -- the words of the client records' settings (for how long after the last appointment a practitioner still
// reads a customer's record), read by `settings_labels.dart`: a key that is not a client record's goes on to [rest].
import '../../../l10n/app_localizations.dart';

/// The name of the client record setting [key], else what [rest] says of it.
String clientRecordSettingLabel(
  AppLocalizations l10n,
  String key,
  String Function(AppLocalizations, String) rest,
) => switch (key) {
  'client_records.access_window_months' => l10n.settingLabelClientRecordsAccessWindowMonths,
  _ => rest(l10n, key),
};

/// The hint of the client record setting [key], else what [rest] says of it.
String? clientRecordSettingHint(
  AppLocalizations l10n,
  String key,
  String? Function(AppLocalizations, String) rest,
) => switch (key) {
  'client_records.access_window_months' => l10n.settingHintClientRecordsAccessWindowMonths,
  _ => rest(l10n, key),
};
