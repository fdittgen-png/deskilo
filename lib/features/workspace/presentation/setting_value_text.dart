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
import 'calendar_setting_words.dart';
import 'session_request_setting_words.dart';
import 'session_room_setting_words.dart';
import 'settings_labels.dart';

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
        value,
};

/// #4652 -- a rule's [value] in words, without its unit: yes or no, a number as the reader writes it, anything else as
/// it is stored.
String plainSettingValue(BuildContext context, Object? value) => switch (value) {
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
  final shown = d.type == SettingType.choice ? settingChoiceLabel(l10n, d.key, '$value') : plainSettingValue(context, value);
  final unit = settingUnitLabel(l10n, d.unit);
  // the unit of a text names what is typed (an address), and says nothing beside it
  return unit.isEmpty || shown.isEmpty || d.type == SettingType.text ? shown : l10n.settingValueWithUnit(shown, unit);
}

/// "Now: …" of [d]: an amount as money, a choice by its name, anything else as [shown] with its unit.
String settingNowText(AppLocalizations l10n, SettingDefinition d, Object? value, String shown, MinorMoney money) {
  if (isMinorMoneySetting(d) && value is num) return l10n.settingCurrentValue(money(value.toInt()), '').trim();
  if (d.type == SettingType.choice) {
    return l10n.settingCurrentValue(settingChoiceLabel(l10n, d.key, '$value'), settingUnitLabel(l10n, d.unit)).trim();
  }
  return l10n.settingCurrentValue(shown, settingUnitLabel(l10n, d.unit));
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
