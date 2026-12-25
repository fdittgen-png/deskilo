// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../workspace/presentation/business_kind_names.dart';
import '../domain/discovery_paging.dart';

/// What Discover says where it has no place to show, in the list as on the map: no saved place, what to type before a search,
/// or what was looked for and the way to start over.
class DiscoveryNothing extends StatelessWidget {
  const DiscoveryNothing({
    super.key,
    required this.filter,
    required this.savedOnly,
    required this.onClear,
    required this.onAllKinds,
    required this.onClearFacets,
  });

  /// #3554 -- the words and the kind that were asked for.
  final DiscoveryFilter filter;
  final bool savedOnly;

  /// Empties the search: the way out of a query with no result.
  final VoidCallback onClear;

  /// Drops the chosen kind: the way out of a kind with no result.
  final VoidCallback onAllKinds;

  /// #2832 -- drops the facts asked for: the way out of a result with none.
  final VoidCallback onClearFacets;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, typed = filter.query.trim();
    Widget way(String key, String label, VoidCallback onPressed) =>
        // recorder-key-exempt: every way out is keyed by its caller
        FilledButton.tonal(key: ValueKey(key), onPressed: onPressed, child: Text(label));
    Widget clear() => way('directory-clear-search', l10n.discoveryClearSearch, onClear);
    if (savedOnly) {
      return MeNothing(
        key: const ValueKey('directory-empty-saved'),
        icon: Icons.bookmark_border_rounded,
        text: l10n.discoveryNoSaved,
      );
    }
    // #2832 -- facts asked for and no business that answered publishes all of them: said as that (a directory that was not
    // asked is the notice's), with the way back to every business
    if (filter.hasFacets) {
      return MeNothing(
        key: const ValueKey('directory-facet-no-match'),
        icon: Icons.search_off_rounded,
        text: l10n.discoveryFacetNoMatch,
        button: way('directory-facet-clear', l10n.discoveryFiltersClear, onClearFacets),
      );
    }
    // #3554 -- a kind chosen and nothing of it found: said with the kind's name, with the way back to every kind (and out
    // of the words typed)
    if (filter.kind case final kind?) {
      return MeNothing(
        key: const ValueKey('directory-kind-no-match'),
        icon: Icons.search_off_rounded,
        text: l10n.discoveryKindNoMatch(businessKindChipLabel(l10n, kind) ?? kind),
        button: Wrap(
          alignment: WrapAlignment.center,
          spacing: MeSpace.s2,
          runSpacing: MeSpace.s2,
          children: [
            way('directory-kind-show-all', l10n.discoveryKindAll, onAllKinds),
            if (typed.isNotEmpty) clear(),
          ],
        ),
      );
    }
    return typed.isEmpty
        ? MeNothing(
            key: const ValueKey('directory-start'),
            icon: Icons.travel_explore_outlined,
            text: l10n.discoveryStartTitle,
            hint: l10n.discoveryStartBody,
          )
        : MeNothing(
            key: const ValueKey('directory-no-match'),
            icon: Icons.search_off_rounded,
            text: l10n.discoveryNoMatchTitle(typed),
            button: clear(),
          );
  }
}
