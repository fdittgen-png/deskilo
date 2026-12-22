// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The business's own word on partial delivery and on how goods change hands, as its settings hold them.
import '../../../core/settings/setting_defaults.g.dart';
import '../../../core/settings/settings.dart';
import 'document_handover.dart';

const _partialDeliverySetting = 'sales.partial_delivery';

/// Whether the business allows orders to be delivered in parts, as [settings] say; null while they say what the default
/// says, or are not read.
bool? partialDeliveryOfBusiness(SettingsSet? settings) {
  if (settings == null || !settings.definitions.containsKey(_partialDeliverySetting)) return null;
  final said = settings.read<bool>(_partialDeliverySetting);
  return said == SettingDefaults.salesPartialDelivery ? null : said;
}

const _deliveryModeSetting = 'sales.default_delivery_mode';

/// How the goods of a new quote or order change hands when it does not say so, as [settings] say; the default while they
/// are not read or do not know it.
DeliveryMode defaultDeliveryModeOf(SettingsSet? settings) => DeliveryMode.of(
  settings == null || !settings.definitions.containsKey(_deliveryModeSetting)
      ? SettingDefaults.salesDefaultDeliveryMode
      : settings.read<String>(_deliveryModeSetting),
);
