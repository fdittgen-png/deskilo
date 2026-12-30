// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4291, #4996 -- the words of the quotes' settings (how long a quote stays valid, the step of the line numbers of
// quotes and orders, the largest discount on an order, its partial delivery, how goods change hands), read by `settings_labels.dart`: a key that is not one of them
// goes on to [rest].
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
  'sales.max_order_discount_percent' => l10n.settingLabelSalesMaxOrderDiscount,
  'sales.open_orders_per_connection' => l10n.settingLabelSalesOpenOrdersPerConnection,
  'sales.partial_delivery' => l10n.settingLabelSalesPartialDelivery,
  'sales.delivery_charges' => l10n.settingLabelSalesDeliveryCharges,
  'sales.default_delivery_mode' => l10n.settingLabelSalesDefaultDeliveryMode,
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
  'sales.max_order_discount_percent' => l10n.settingHintSalesMaxOrderDiscount,
  'sales.open_orders_per_connection' => l10n.settingHintSalesOpenOrdersPerConnection,
  'sales.partial_delivery' => l10n.settingHintSalesPartialDelivery,
  'sales.delivery_charges' => l10n.settingHintSalesDeliveryCharges,
  'sales.default_delivery_mode' => l10n.settingHintSalesDefaultDeliveryMode,
  _ => rest(l10n, key),
};
