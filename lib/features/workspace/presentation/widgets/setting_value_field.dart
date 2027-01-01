// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4501 (MD-01) -- the control a setting's value is edited with, read from the setting's own metadata: a yes/no is a switch, an enum is
// a choice among the setting's choices, anything else is typed. A stored value that is none of the choices stays visible, flagged, until
// it is changed.
import 'package:flutter/material.dart';

import '../../../../core/settings/settings.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../setting_value_text.dart';
import '../settings_labels.dart';

/// The key of the value in the sheet's form controllers.
const _valueField = 'value';

/// The control that holds the value of [definition]; [refresh] redraws the sheet after a pick. [money] formats an
/// amount kept in minor units (#5061): its field says the typed figure as money, and its bounds as money.
Widget settingValueField(AppLocalizations l10n, SettingDefinition definition, FormControllers fields, VoidCallback refresh, {MinorMoney? money}) {
  final d = definition;
  final text = fields.text(_valueField);
  final asMoney = money != null && isMinorMoneySetting(d);
  return switch (d.type) {
    SettingType.boolean => AppSwitchRow(
      key: const ValueKey('setting-value'),
      title: l10n.biPrintColValue,
      value: bool.tryParse(text.trim()) ?? false,
      onChanged: (on) {
        fields[_valueField].text = '$on';
        refresh();
      },
    ),
    SettingType.choice => AppDropdownField<String>(
      key: const ValueKey('setting-value'),
      label: l10n.biPrintColValue,
      value: text,
      error: d.choices.contains(text) ? null : l10n.masterDataUnlisted,
      items: [
        if (!d.choices.contains(text)) (text, text),
        // #5061 -- each choice by its name, never its code
        for (final c in d.choices) (c, settingChoiceLabel(l10n, d.key, c)),
      ],
      onChanged: (v) {
        fields[_valueField].text = v ?? '';
        refresh();
      },
    ),
    _ => AppTextField(
      key: const ValueKey('setting-value'),
      controller: fields[_valueField],
      fieldKey: _valueField,
      label: l10n.biPrintColValue,
      // an amount in minor units names no "currency units": the typed figure is said as money below it
      suffixText: asMoney ? null : settingUnitLabel(l10n, d.shownUnit, int.tryParse(text.trim())),
      keyboardType: TextInputType.text,
      maxLength: d.type == SettingType.text ? d.max?.toInt() : null,
      helper: asMoney ? _moneyHelper(l10n, d, text, money) : settingRangeLabel(l10n, d),
      onChanged: (_) => refresh(),
    ),
  };
}

/// The typed figure of an amount in minor units as money, then its bounds as money.
String? _moneyHelper(AppLocalizations l10n, SettingDefinition d, String text, MinorMoney money) {
  final typed = int.tryParse(text.trim());
  final lines = [if (typed != null) money(typed), ?settingRangeText(l10n, d, money)];
  return lines.isEmpty ? null : lines.join('\n');
}
