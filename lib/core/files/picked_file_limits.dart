// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5145 -- the largest file each kind of import a person picks or drops
// reads, as the settings say. A registry that predates a key (an older
// server) keeps its default. The bank statement keeps its own
// (`bank.import_max_bytes`, BankImportSettings).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/active_settings.dart';
import '../settings/setting_defaults.g.dart';
import '../settings/settings.dart';

/// A kind of picked file whose size a setting bounds.
enum PickedFileKind {
  /// A configuration file a restore reads.
  workspaceRestore(
    'workspace.restore_max_bytes',
    SettingDefaults.workspaceRestoreMaxBytes,
  ),

  /// A supplier e-invoice received in the inbox.
  supplierEInvoice(
    'einvoice.inbox_max_bytes',
    SettingDefaults.einvoiceInboxMaxBytes,
  ),

  /// A report design or a positioned layout file.
  reportDesign(
    'reports.design_import_max_bytes',
    SettingDefaults.reportsDesignImportMaxBytes,
  ),

  /// A file of the accountant's valuations.
  assetValuation(
    'assets.valuation_import_max_bytes',
    SettingDefaults.assetsValuationImportMaxBytes,
  ),

  /// A file with customers, suppliers, items or opening stock from another system.
  takeOn('take_on.max_bytes', SettingDefaults.takeOnMaxBytes);

  const PickedFileKind(this.settingKey, this.fallback);

  /// The setting that holds the limit, in bytes.
  final String settingKey;

  /// The registry's default, for a registry that does not know the key.
  final int fallback;

  /// The limit [settings] give this kind.
  int maxBytesIn(SettingsSet? settings) =>
      settings != null && settings.definitions.containsKey(settingKey)
      ? settings.read<int>(settingKey)
      : fallback;
}

/// The largest file of [PickedFileKind] the active space reads, in bytes.
final pickedFileLimitProvider = Provider.family<int, PickedFileKind>(
  (ref, kind) => kind.maxBytesIn(ref.watch(activeSettingsProvider)),
);
