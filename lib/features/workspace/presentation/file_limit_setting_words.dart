// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5145 -- the words of the largest file each import reads (a restore, the supplier e-invoice inbox, a report design,
// the accountant's valuations), read by `settings_labels.dart`: a key that is not one of them goes on to [rest].
import '../../../l10n/app_localizations.dart';

/// The name of the file limit setting [key], else what [rest] says of it.
String fileLimitSettingLabel(
  AppLocalizations l10n,
  String key,
  String Function(AppLocalizations, String) rest,
) => switch (key) {
  'workspace.restore_max_bytes' => l10n.settingLabelWorkspaceRestoreMaxBytes,
  'einvoice.inbox_max_bytes' => l10n.settingLabelEinvoiceInboxMaxBytes,
  'reports.design_import_max_bytes' => l10n.settingLabelReportsDesignImportMaxBytes,
  'assets.valuation_import_max_bytes' => l10n.settingLabelAssetsValuationImportMaxBytes,
  _ => rest(l10n, key),
};

/// The hint of the file limit setting [key], else what [rest] says of it.
String? fileLimitSettingHint(
  AppLocalizations l10n,
  String key,
  String? Function(AppLocalizations, String) rest,
) => switch (key) {
  'workspace.restore_max_bytes' => l10n.settingHintWorkspaceRestoreMaxBytes,
  'einvoice.inbox_max_bytes' => l10n.settingHintEinvoiceInboxMaxBytes,
  'reports.design_import_max_bytes' => l10n.settingHintReportsDesignImportMaxBytes,
  'assets.valuation_import_max_bytes' => l10n.settingHintAssetsValuationImportMaxBytes,
  _ => rest(l10n, key),
};
