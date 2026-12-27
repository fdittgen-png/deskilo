// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2573 — where the cost of a purchase line belongs: no particular place, a
// site of the space, or one of its levels or offices. The server checks that
// the place is the space's own.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/places/plan_places.dart';
import '../../../../core/ui/place_choice/place_choice_field.dart';
import '../../../../core/ui/place_choice/place_tree.dart';
import '../../domain/purchase.dart';

/// The field of the place a purchase line's cost belongs to. A business without sites or a plan has nothing to choose from
/// and is not asked.
class PurchasePlaceField extends StatelessWidget {
  const PurchasePlaceField({
    required this.value,
    required this.onChanged,
    required this.fieldKey,
    super.key,
  });

  /// The control's key, for the task recorder and the tests.
  final String fieldKey;
  final PurchasePlace? value;
  final ValueChanged<PurchasePlace?> onChanged;

  @override
  Widget build(BuildContext context) => PlaceChoiceField(
    look: PlaceLineLook(keyPrefix: fieldKey, nameOf: (_) => value?.name),
    label: context.l10n.purchasesPlace,
    kinds: const {PlaceKind.site, PlaceKind.level, PlaceKind.office},
    chosen: switch (value) {
      final place? => (kind: place.kind, id: place.id),
      null => null,
    },
    noneLabel: context.l10n.purchasesPlaceNone,
    retryKey: ValueKey('$fieldKey-retry'),
    hiddenWhenEmpty: true,
    onChanged: (p) => onChanged(p == null ? null : PurchasePlace(kind: p.kind.name, id: p.id, name: p.name)),
  );
}
