// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4545 -- THE unit picker of a line: a sale, a quote, a purchase, a receipt, an engagement. It offers what the one rule offers
// (`lineUnitOfferProvider`) and nothing else; a unit the line holds that is outside the offer stays shown and is flagged.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../domain/line_unit.dart';
import '../../providers/line_unit_offer.dart';
import '../standalone/line_unit_text.dart';

export '../../providers/line_unit_offer.dart' show LineUnitUse;

/// Whether [code] (the empty one is "none yet") is a unit [units] offers.
bool unitIsListed(List<LineUnit> units, String code) => code.isEmpty || units.any((u) => u.code == code);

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

  /// Whether a unit must be chosen: otherwise "no unit" is offered.
  final bool required;

  /// How a unit is worded when its own words differ from the business's (a built-in's name); null: the business's.
  final String Function(LineUnit unit)? wordOf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final offer = ref.watch(lineUnitOfferProvider((workspaceId: workspaceId, itemId: itemId, supplierId: supplierId, use: use, builtIn: builtIn)));
    final listed = offer.loading || unitIsListed(offer.units, value);
    return AppDropdownField<String>(
      // a value that changes from outside (a line removed above) is drawn again
      key: ValueKey('unit-$value'),
      label: label,
      value: value.isEmpty && required ? null : value,
      error: listed ? errorText : l.masterDataUnlisted,
      items: [
        if (!listed || (offer.loading && value.isNotEmpty)) (value, value),
        if (!required) ('', l.masterDataNoUnit),
        for (final u in offer.units) (u.code, wordOf?.call(u) ?? lineUnitName(l, code: u.code, label: u.label)),
      ],
      onChanged: enabled && !offer.loading ? (v) => onChanged(v ?? '') : null,
    );
  }
}
