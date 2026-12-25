// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What Discover is narrowed by, in the two lines every page of Me has under its name: the list or the map, with what the
// person saved and what a business has to publish at the end of the line; then the kinds of business.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/me_kit/me_narrow.dart';
import '../../../core/ui/me_kit/me_source_chip.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../domain/discovery_paging.dart';
import '../domain/public_workspace.dart';
import '../providers/saved_places_providers.dart';
import 'discovery_facet_filters.dart';
import 'discovery_kind_chips.dart';

/// Which of the listed places are shown: all of them, or `only` those saved on this device. Saved places exist for someone
/// signed in at the personal home, and only they `can` narrow by them.
typedef DiscoverSaved = ({bool can, bool only, bool Function(PublicWorkspace place) shows});

/// What [DiscoverSaved] is now.
DiscoverSaved discoverSaved(WidgetRef ref) {
  final can = ref.watch(savedPlacesNamespaceProvider).value != null;
  final only = can && ref.watch(discoverSavedOnlyProvider);
  // empty-ok: what is saved here marks the listed places and stands in for no answer of a server
  final saved = ref.watch(savedPlacesProvider).value ?? const [];
  return (can: can, only: only, shows: (place) => !only || saved.any((kept) => kept.matches(place)));
}

class DiscoveryNarrowing extends ConsumerWidget {
  const DiscoveryNarrowing({
    super.key,
    required this.filter,
    required this.map,
    required this.onMap,
    required this.onKind,
    required this.onFacts,
  });

  final DiscoveryFilter filter;

  /// Whether the map is shown.
  final bool map;
  final ValueChanged<bool> onMap;
  final ValueChanged<String?> onKind;
  final void Function(List<String> amenities, List<String> accessibility) onFacts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, saved = discoverSaved(ref);
    final amenities = filter.amenities, accessibility = filter.accessibility;
    return MeNarrowing(
      choice: MeChoice<bool>(
        key: const ValueKey('directory-view-switch'),
        views: [
          (value: false, label: l10n.portalList, key: const ValueKey('directory-view-list')),
          (value: true, label: l10n.portalMap, key: const ValueKey('directory-view-map')),
        ],
        chosen: map,
        // recorder-key-exempt: each view has its own key
        onChosen: onMap,
      ),
      end: [
        for (final named in const [true, false])
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: named ? MeSpace.s2 : 0,
            children: [
              if (saved.can)
                _Saved(
                  named: named,
                  only: saved.only,
                  // recorder-key-exempt: the chip and the sign carry the key of the saved filter
                  onPressed: () => ref.read(discoverSavedOnlyProvider.notifier).toggle(),
                ),
              DiscoveryFacetFilters(
                named: named,
                amenities: amenities,
                accessibility: accessibility,
                // recorder-key-exempt: a data callback; the button that opens the filters carries its key
                onChanged: onFacts,
              ),
            ],
          ),
      ],
      line: DiscoveryKindChips(
        selected: filter.kind,
        // recorder-key-exempt: a data callback; each chip carries the key of its kind
        onChanged: onKind,
        facts: [...amenities, ...accessibility],
        onDropped: (id) => onFacts(
          [
            for (final a in amenities)
              if (a != id) a,
          ],
          [
            for (final a in accessibility)
              if (a != id) a,
          ],
        ),
        onClear: () => onFacts(const [], const []),
      ),
    );
  }
}

/// Only the places the person saved on this device.
class _Saved extends StatelessWidget {
  const _Saved({required this.named, required this.only, required this.onPressed});

  final bool named;
  final bool only;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    const key = ValueKey('directory-saved-filter');
    final label = context.l10n.discoverySavedFilter, icon = only ? Icons.bookmark_rounded : Icons.bookmark_border_rounded;
    return named
        ? MeSourceChip(chipKey: key, label: label, icon: icon, selected: only, onSelected: onPressed)
        : IconButton(key: key, tooltip: label, isSelected: only, icon: Icon(icon), onPressed: onPressed);
  }
}
