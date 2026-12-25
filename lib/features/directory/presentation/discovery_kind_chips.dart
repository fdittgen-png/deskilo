// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3554 -- Discover narrows by kind of business. The chips are the app's own catalogue, never the kinds the loaded results
// contain: a practice on a source's second page is still choosable. They stand above the results, so a chosen kind stays
// chosen while a listing loads, finds nothing or fails; "All kinds" is always the way back. No counts: a partly loaded
// listing cannot say how many there are. #2832 -- the facts asked for stand before them, each with the way to let go of it.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/me_kit/me_narrow.dart';
import '../../../core/ui/me_kit/me_source_chip.dart';
import '../../workspace/presentation/business_kind_names.dart';
import 'public_facet_labels.dart';

class DiscoveryKindChips extends StatelessWidget {
  const DiscoveryKindChips({
    required this.selected,
    required this.onChanged,
    this.facts = const [],
    this.onDropped,
    this.onClear,
    super.key,
  });

  /// The chosen kind code, or null for every kind.
  final String? selected;
  final ValueChanged<String?> onChanged;

  /// The facts asked for, by their catalogue ids; one of them let go, and all of them.
  final List<String> facts;
  final ValueChanged<String>? onDropped;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final kinds = [
      for (final code in discoverableBusinessKinds)
        if (businessKindChipLabel(l10n, code) case final label?) (code: code, label: label),
    ];
    final asked = [
      for (final id in facts)
        InputChip(
          key: ValueKey('directory-filter-chip-$id'),
          label: Text(publicFacetLabel(l10n, id)),
          onDeleted: () => onDropped?.call(id),
        ),
      if (facts.isNotEmpty) ...[
        TextButton(
          key: const ValueKey('directory-filters-clear'),
          onPressed: onClear,
          child: Text(l10n.discoveryFiltersClear),
        ),
        const MeChipDivider(),
      ],
    ];
    return MeChipLine(
      key: const ValueKey('directory-kind-chips'),
      label: l10n.discoveryKindsLabel,
      // where facts are asked for, the line begins with them
      chosen: asked.isNotEmpty ? null : kinds.indexWhere((kind) => kind.code == selected) + 1,
      chips: [
        ...asked,
        MeSourceChip(
          chipKey: const ValueKey('directory-kind-all'),
          label: l10n.discoveryKindAll,
          icon: Icons.layers_outlined,
          selected: selected == null,
          onSelected: () => onChanged(null),
        ),
        for (final kind in kinds)
          MeSourceChip(
            chipKey: ValueKey('directory-kind-${kind.code}'),
            label: kind.label,
            selected: selected == kind.code,
            onSelected: () => onChanged(kind.code),
          ),
      ],
    );
  }
}
