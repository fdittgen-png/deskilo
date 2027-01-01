// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5061 -- a setting's value as a person reads it: a choice by its name, never its code ("add_one"); an amount the
// registry keeps in minor units of the business currency as money ("€500.00", never "50,000 currency units"). The
// stored value and how it is typed do not change.
import 'package:flutter/widgets.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/settings/settings.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/setup_status.dart' show setupGoalSettingKey;
import 'business_kind_names.dart';
import 'calendar_setting_words.dart';
import 'session_request_setting_words.dart';
import 'session_room_setting_words.dart';
import 'settings_labels.dart';
import 'setup_goal_setting_words.dart';
import 'till_second_person_setting_words.dart';

/// Formats an amount in minor units as money in the business's currency.
typedef MinorMoney = String Function(int minor);

/// Whether [d] is an amount kept in minor units of the business currency (`stock.cycle_count_high_value_minor`).
bool isMinorMoneySetting(SettingDefinition d) => d.unit == 'currency units' && d.key.endsWith('_minor');

/// The name of the choice [value] of the setting [key]; a choice this app does not name is shown as it is stored.
String settingChoiceLabel(AppLocalizations l10n, String key, String value) => switch ((key, value)) {
  ('stock.repeated_scan', 'add_one') => l10n.settingChoiceStockRepeatedScanAddOne,
  ('stock.repeated_scan', 'ask_quantity') => l10n.settingChoiceStockRepeatedScanAskQuantity,
  ('stock.group_default_tag_mode', 'none') => l10n.itemGroupTagNone,
  ('stock.group_default_tag_mode', 'per_batch') => l10n.itemGroupTagBatch,
  ('stock.group_default_tag_mode', 'per_unit') => l10n.itemGroupTagUnit,
  ('stock.price_rounding', 'none') => l10n.itemGroupRoundingNone,
  // #3637
  ('sessions.kept_deposit_treatment', '') => l10n.settingChoiceSessionsKeptDepositTreatmentNone,
  ('sessions.kept_deposit_treatment', 'kept_invoiced') => l10n.settingChoiceSessionsKeptDepositTreatmentKeptInvoiced,
  ('sessions.kept_deposit_treatment', 'indemnity') => l10n.settingChoiceSessionsKeptDepositTreatmentIndemnity,
  ('sessions.kept_deposit_treatment', 'returned') => l10n.settingChoiceSessionsKeptDepositTreatmentReturned,
  ('counter.commissioning_mode', 'warn') => l10n.settingChoiceCounterCommissioningModeWarn, // #4932
  ('counter.commissioning_mode', 'enforce') => l10n.settingChoiceCounterCommissioningModeEnforce,
  ('counter.fiscal_obligation', 'none') => l10n.settingChoiceCounterFiscalObligationNone, // #5230
  ('counter.fiscal_obligation', 'register_required') => l10n.settingChoiceCounterFiscalObligationRegister,
  ('sales.default_delivery_mode', 'as_is') => l10n.handoverModeAsIs,
  ('sales.default_delivery_mode', 'counter') => l10n.handoverModeCounter,
  ('sales.default_delivery_mode', 'pickup') => l10n.handoverModePickup,
  ('sales.default_delivery_mode', 'delivered') => l10n.handoverModeDelivered,
  _ =>
    sessionRequestChoiceLabel(l10n, key, value) ??
        sessionRoomChoiceLabel(l10n, key, value) ??
        calendarChoiceLabel(l10n, key, value) ??
        _everydayChoiceLabel(l10n, key, value) ??
        value,
};

/// The name of the choice [value] of a setting about the shop, the menu, the till, purchases, badges and what a booking
/// costs; null when [key] is not one of them or the value is one this app does not name.
String? _everydayChoiceLabel(AppLocalizations l10n, String key, String value) => switch ((key, value)) {
  ('business.shop_type', final type) => shopTypeLabel(l10n, type),
  (setupGoalSettingKey, _) => setupGoalChoiceLabel(l10n, key, value),
  // an activity is called as the menu calls it
  ('menu.staff_first_activity' || 'menu.member_first_activity', 'reserve') => l10n.shellReserveButton,
  ('menu.staff_first_activity' || 'menu.member_first_activity', 'calendar') => l10n.tabCalendar,
  ('menu.staff_first_activity' || 'menu.member_first_activity', 'classes') => l10n.sessionBookingTitle,
  ('menu.staff_first_activity' || 'menu.member_first_activity', 'till') => l10n.tillTitle,
  ('counter.customerless_sales', 'allowed') => l10n.settingChoiceCounterCustomerlessSalesAllowed,
  ('counter.customerless_sales', 'refused') => l10n.settingChoiceCounterCustomerlessSalesRefused,
  ('counter.document_channel', 'share') => l10n.settingChoiceCounterDocumentChannelShare,
  ('counter.document_channel', 'print') => l10n.settingChoiceCounterDocumentChannelPrint,
  ('counter.document_channel', 'both') => l10n.settingChoiceCounterDocumentChannelBoth,
  ('purchase.item_cost_method', 'average') => l10n.settingChoicePurchaseItemCostMethodAverage,
  ('purchase.item_cost_method', 'last') => l10n.settingChoicePurchaseItemCostMethodLast,
  ('security.badge_signin_where', 'enrolled_kiosks') => l10n.kioskSigninWhereKiosks,
  ('security.badge_signin_where', 'any_device') => l10n.kioskSigninWhereAnyDevice,
  ('instance.new_businesses', 'open') => l10n.settingChoiceInstanceOpen,
  ('instance.new_businesses', 'closed') => l10n.settingChoiceInstanceClosed,
  ('sessions.late_cancel_cost' || 'sessions.no_show_cost', 'credit') => l10n.settingChoiceSessionsCostCredit,
  ('sessions.late_cancel_cost' || 'sessions.no_show_cost', 'nothing') => l10n.settingChoiceSessionsCostNothing,
  _ => tillSecondPersonChoiceLabel(l10n, key, value),
};

/// #4652 -- a rule's [value] in words, without its unit: yes or no, a number as the reader writes it, anything else as
/// it is stored.
String _plainSettingValue(BuildContext context, Object? value) => switch (value) {
  true => context.l10n.compareYes,
  false => context.l10n.compareNo,
  final num n => appFormatOf(context).number(n),
  _ => '$value',
};

/// The [value] of [d] alone, as it stands in a list of values: an amount as money, a choice by its name, anything else
/// with its unit. Empty when nothing is set.
String settingValueText(BuildContext context, SettingDefinition d, Object? value) {
  final l10n = context.l10n;
  if (isMinorMoneySetting(d) && value is num) return appFormatOf(context).money(value.toInt());
  final shown = d.type == SettingType.choice ? settingChoiceLabel(l10n, d.key, '$value') : _plainSettingValue(context, value);
  final unit = settingUnitLabel(l10n, d.shownUnit, value is num ? value : null);
  // the unit of a text names what is typed (an address), and says nothing beside it
  return unit.isEmpty || shown.isEmpty || d.type == SettingType.text ? shown : l10n.settingValueWithUnit(shown, unit);
}

/// The bounds of [d] as [settingRangeLabel] says them, an amount's bounds as money.
String? settingRangeText(AppLocalizations l10n, SettingDefinition d, MinorMoney money) {
  if (!isMinorMoneySetting(d)) return settingRangeLabel(l10n, d);
  final min = d.min, max = d.max;
  if (min != null && max != null) return l10n.settingRange(money(min.toInt()), money(max.toInt()), '').trim();
  if (min != null) return l10n.settingMinOnly(money(min.toInt()), '').trim();
  if (max != null) return l10n.settingMaxOnly(money(max.toInt()), '').trim();
  return null;
}
