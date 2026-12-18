// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2573 — where the cost of a purchase line belongs: no particular place, a
// site of the space, or one of its levels or offices (each office under its
// level). The server checks that the place is the space's own.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../domain/purchase.dart';
import '../../providers/purchase_providers.dart';

class PurchasePlaceField extends ConsumerWidget {
  const PurchasePlaceField({
    required this.workspaceId,
    required this.value,
    required this.onChanged,
    required this.fieldKey,
    super.key,
  });

  /// The control's key, for the task recorder and the tests.
  final String fieldKey;
  final String workspaceId;
  final PurchasePlace? value;
  final ValueChanged<PurchasePlace?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final places =
        ref.watch(purchasePlacesProvider(workspaceId)).value ??
        const <PurchasePlace>[];
    // A space without sites or a plan has nothing to choose from.
    if (places.isEmpty) return const SizedBox.shrink();
    return AppDropdownField<PurchasePlace?>(
      key: ValueKey(fieldKey),
      value: places.contains(value) ? value : null,
      label: l10n.purchasesPlace,
      items: [
        (null, l10n.purchasesPlaceNone),
        for (final p in places) (p, p.name),
      ],
      onChanged: onChanged,
    );
  }
}
