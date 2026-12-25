// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2832 -- Discover narrows by what businesses publish: facilities and accessibility, from the public contract's own
// catalogues, never from what the loaded results happen to contain. A business that publishes nothing about a fact is
// unknown for it, and a directory that cannot filter is said to have not been asked. The choice stays while a listing
// loads, finds nothing or fails; "Clear filters" is always the way back.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/me_kit/me_peek.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_source_chip.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../domain/public_facets.dart';
import 'public_facet_labels.dart';

/// The way to the facts, with how many are asked for.
class DiscoveryFacetFilters extends StatelessWidget {
  const DiscoveryFacetFilters({
    required this.amenities,
    required this.accessibility,
    required this.onChanged,
    this.named = true,
    super.key,
  });

  /// The catalogue ids asked for.
  final List<String> amenities, accessibility;
  final void Function(List<String> amenities, List<String> accessibility) onChanged;

  /// Whether it says what it is; a sign alone where there is no room for the word.
  final bool named;

  int get _count => amenities.length + accessibility.length;

  Future<void> _open(BuildContext context) async {
    final chosen = await showAppSheet<(List<String>, List<String>)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FacetSheet(amenities: amenities, accessibility: accessibility),
    );
    if (chosen != null) onChanged(chosen.$1, chosen.$2);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, count = _count;
    final label = count == 0 ? l10n.calendarFilters : l10n.discoveryFiltersButtonCount(count);
    return named
        ? MeSourceChip(
            chipKey: const ValueKey('directory-filters-open'),
            label: label,
            icon: Icons.tune_rounded,
            selected: count > 0,
            onSelected: () => _open(context),
          )
        : IconButton(
            key: const ValueKey('directory-filters-open'),
            tooltip: label,
            isSelected: count > 0,
            icon: Badge(isLabelVisible: count > 0, label: Text('$count'), child: const Icon(Icons.tune_rounded)),
            onPressed: () => _open(context),
          );
  }
}

class _FacetSheet extends StatefulWidget {
  const _FacetSheet({required this.amenities, required this.accessibility});

  final List<String> amenities, accessibility;

  @override
  State<_FacetSheet> createState() => _FacetSheetState();
}

class _FacetSheetState extends State<_FacetSheet> {
  late final _amenities = {...widget.amenities};
  late final _accessibility = {...widget.accessibility};

  List<Widget> _group(String title, String field, Set<String> chosen, String keyPrefix) => [
    MeHeading(title),
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4),
      child: Wrap(
        spacing: MeSpace.s2,
        runSpacing: MeSpace.s1,
        children: [
          for (final id in PublicFacets.ids(field))
            MeSourceChip(
              chipKey: ValueKey('$keyPrefix-$id'),
              label: publicFacetLabel(context.l10n, id),
              selected: chosen.contains(id),
              onSelected: () => setState(() => chosen.contains(id) ? chosen.remove(id) : chosen.add(id)),
            ),
        ],
      ),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return MeSheet(
      title: l10n.discoveryFiltersTitle,
      closeKey: const ValueKey('directory-filters-close'),
      button: FilledButton(
        key: const ValueKey('directory-filters-show'),
        onPressed: () => Navigator.of(context).pop(([..._amenities], [..._accessibility])),
        child: Text(l10n.discoveryFiltersShow),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ..._group(l10n.discoveryFiltersAmenities, 'amenities', _amenities, 'directory-facet-amenity'),
            ..._group(l10n.discoveryFiltersAccessibility, 'accessibility', _accessibility, 'directory-facet-access'),
            Padding(
              padding: const EdgeInsets.all(MeSpace.s4),
              child: Text(
                l10n.discoveryFiltersNote,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: MeTokens.of(context).secondaryText),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
