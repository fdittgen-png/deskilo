// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The map in a window that has no room for the list beside it: the places are cards to swipe through under it. The pin and
// the card in front are the same selection.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/me_kit/me_card.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../domain/discovery_paging.dart';
import '../domain/public_workspace.dart';
import 'directory_carousel.dart';

class DiscoveryMapView extends StatelessWidget {
  const DiscoveryMapView({
    super.key,
    required this.map,
    required this.results,
    required this.places,
    required this.selected,
    required this.onSelect,
    required this.onOpen,
    required this.onRetry,
  });

  final Widget map;
  final DiscoveryResults results;

  /// Those of [results] that are shown.
  final List<PublicWorkspace> places;
  final PublicWorkspace? selected;
  final ValueChanged<PublicWorkspace> onSelect;
  final ValueChanged<PublicWorkspace> onOpen;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // the list says it under the places of the source; here there is no such place
    final failed = [
      for (final origin in results.unavailable)
        if (!results.refused.contains(origin)) origin,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (failed.isNotEmpty)
          MeNotice(
            key: const ValueKey('directory-map-sources-failed'),
            text: '${l10n.discoveryDirectoriesDidNotAnswer(failed.length)}\n${failed.join('\n')}',
            action: l10n.commonRetry,
            actionKey: const ValueKey('directory-map-sources-retry'),
            onAction: onRetry,
          ),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(child: map),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: SafeArea(
                  top: false,
                  child: places.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(MeSpace.s4),
                          child: MeCard(child: Text(l10n.discoveryStartTitle)),
                        )
                      : DirectoryCarousel(
                          workspaces: places,
                          selected: selected,
                          onSelect: onSelect,
                          onOpen: onOpen,
                        ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
