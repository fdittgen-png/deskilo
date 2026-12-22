// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The business's own word on partial delivery, as its settings hold it.
import '../../../core/settings/setting_defaults.g.dart';
import '../../../core/settings/settings.dart';

const _partialDeliverySetting = 'sales.partial_delivery';

/// Whether the business allows orders to be delivered in parts, as [settings] say; null while they say what the default
/// says, or are not read.
bool? partialDeliveryOfBusiness(SettingsSet? settings) {
  if (settings == null || !settings.definitions.containsKey(_partialDeliverySetting)) return null;
  final said = settings.read<bool>(_partialDeliverySetting);
  return said == SettingDefaults.salesPartialDelivery ? null : said;
}
