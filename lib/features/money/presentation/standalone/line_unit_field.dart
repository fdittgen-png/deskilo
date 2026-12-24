// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a line is counted in: the units of the item it sells, else the units the business sells in.
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../widgets/line_unit_picker.dart';
import 'goods_unit_field.dart';
import 'line_asks.dart';
import 'line_pricing.dart';
import 'line_unit_text.dart';
import 'standalone_line_form.dart';

/// The unit of the line [form]: the item's own on a goods line, else the units to pick from, with a word where the picked
/// service is sold in a unit the business does not offer.
class LineUnitField extends StatelessWidget {
  const LineUnitField({
    super.key,
    required this.index,
    required this.form,
    required this.workspaceId,
    required this.enabled,
    required this.onChanged,
    this.pricing,
  });

  final int index;
  final StandaloneLineForm form;
  final String workspaceId;
  final bool enabled;
  final VoidCallback onChanged;

  /// The configured prices of the document's lines; null: none are asked for.
  final LinePricing? pricing;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return switch (form.goodsUnit) {
      _? => GoodsUnitField(key: ValueKey('standalone-line-$index-goods-unit-field'), index: index, workspaceId: workspaceId, form: form, enabled: enabled, onChanged: onChanged, locale: appFormatOf(context).locale, pricing: pricing),
      null => LineUnitPicker(
        key: ValueKey('standalone-line-$index-unit'),
        workspaceId: workspaceId,
        label: l.standaloneInvoiceLineUnit,
        value: form.unit, errorText: form.ask(l, StandaloneLineFact.unit),
        required: true,
        enabled: enabled,
        builtIn: form.units,
        wordOf: (u) => freeLineUnitName(l, u),
        helper: switch (form.unitNotOffered) {
          final unit? => l.lineServiceUnitNotOffered(lineUnitName(l, code: unit)),
          null => null,
        },
        onChanged: (code) {
          if (code.isNotEmpty) form.chooseUnit(code);
          onChanged();
        },
      ),
    };
  }
}
