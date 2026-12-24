// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4545 -- THE unit picker of a line: a sale, a quote, a purchase, a receipt, an engagement. It offers what the one rule offers
// (`lineUnitOfferProvider`) and nothing else; a unit the line holds that is outside the offer stays shown and is flagged.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/line_unit.dart';
import '../../providers/line_unit_offer.dart';
import '../../providers/pickable_units_provider.dart' show ItemConversionSaver, itemConversionSaverProvider;
import '../standalone/goods_conversion_dialog.dart';
import '../standalone/line_unit_text.dart';

export '../../providers/line_unit_offer.dart' show LineUnitUse;

/// Whether [code] (the empty one is "none yet") is a unit [units] offers.
bool unitIsListed(List<LineUnit> units, String code) => code.isEmpty || units.any((u) => u.code == code);

/// What the picker answers for its last entry, the one that adds a conversion.
const _addConversion = '#add-conversion';

class LineUnitPicker extends ConsumerWidget {
  const LineUnitPicker({
    super.key,
    required this.workspaceId,
    required this.value,
    required this.onChanged,
    required this.label,
    this.use = LineUnitUse.sell,
    this.itemId,
    this.supplierId,
    this.builtIn = const [],
    this.enabled = true,
    this.errorText,
    this.helper,
    this.required = false,
    this.wordOf,
  });

  final String workspaceId;

  /// The item the line is for: when it is stocked, only the units it converts from are offered.
  final String? itemId;
  final String? supplierId;
  final LineUnitUse use;

  /// The units a free line always offers, before the business's own.
  final List<LineUnit> builtIn;

  /// The unit code the line holds; '' while none is chosen.
  final String value;
  final ValueChanged<String> onChanged;
  final String label;
  final bool enabled;
  final String? errorText;

  /// A line under the field, for what the form has to say about the unit; null: nothing.
  final String? helper;

  /// Whether a unit must be chosen: otherwise "no unit" is offered.
  final bool required;

  /// How a unit is worded when its own words differ from the business's (a built-in's name); null: the business's.
  final String Function(LineUnit unit)? wordOf;

  /// Asks which unit and how many of the item's own unit one of it holds, saves it as the item's conversion, and gives the line the unit.
  Future<void> _add(BuildContext context, WidgetRef ref, LineUnitOffer offer, ItemConversionSaver save) async {
    final l = context.l10n;
    final item = itemId!;
    final base = offer.inventoryUnit!;
    String name(LineUnit u) => lineUnitName(l, code: u.code, label: u.label);
    final unit = await showAppDialog<LineUnit>(
      context: context,
      builder: (context) => SimpleDialog(
        key: const ValueKey('line-unit-add-choice'),
        title: Text(l.lineUnitAddConversionTitle),
        children: [
          for (final u in offer.addable)
            SimpleDialogOption(key: ValueKey('line-unit-add-${u.code}'), onPressed: () => Navigator.of(context).pop(u), child: Text(name(u))),
        ],
      ),
    );
    if (unit == null || !context.mounted) return;
    final baseUnit = offer.units.where((u) => u.code == base).firstOrNull ?? LineUnit(code: base);
    final read = await askConversion(context, unit: name(unit), base: name(baseUnit));
    if (read == null || !context.mounted) return;
    var saved = false;
    final problem = await guardSave(
      domain: 'money',
      message: 'save item conversion failed',
      action: () async => saved = await save(workspaceId: workspaceId, itemId: item, unit: unit.code, factorNum: read.num, factorDen: read.den),
      problem: (_) => l.standaloneInvoiceLineConversionFailed,
    );
    if (!context.mounted) return;
    if (problem != null || !saved) {
      AppSnack.error(context, problem ?? l.standaloneInvoiceLineConversionFailed);
      return;
    }
    refreshItemUnits(ref, workspaceId: workspaceId, itemId: item, supplierId: supplierId);
    onChanged(unit.code);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final save = itemId == null ? null : ref.watch(itemConversionSaverProvider);
    final offer = ref.watch(lineUnitOfferProvider((workspaceId: workspaceId, itemId: itemId, supplierId: supplierId, use: use, builtIn: builtIn)));
    final listed = offer.loading || unitIsListed(offer.units, value);
    return AppDropdownField<String>(
      // a value that changes from outside (a line removed above) is drawn again
      key: ValueKey('unit-$value'),
      label: label,
      value: value.isEmpty && required ? null : value,
      error: listed ? errorText : l.masterDataUnlisted,
      helper: helper,
      items: [
        if (!listed || (offer.loading && value.isNotEmpty)) (value, value),
        if (!required) ('', l.masterDataNoUnit),
        for (final u in offer.units) (u.code, wordOf?.call(u) ?? lineUnitName(l, code: u.code, label: u.label)),
        // the owner's answer (#4545): a unit the item does not convert from asks for the factor, for whoever may edit the item
        if (save != null && offer.restricted && offer.inventoryUnit != null && offer.addable.isNotEmpty) (_addConversion, l.lineUnitAddConversion),
      ],
      onChanged: enabled && !offer.loading
          ? (v) {
              if (v == _addConversion && save != null) {
                unawaited(_add(context, ref, offer, save));
              } else {
                onChanged(v ?? '');
              }
            }
          : null,
    );
  }
}
