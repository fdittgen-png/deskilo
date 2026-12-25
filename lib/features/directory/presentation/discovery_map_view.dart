// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The map in a window that has no room for the list beside it: the places are cards to swipe through under it. The pin and
// the card in front are the same selection.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/me_kit/me_page.dart';
import '../../../core/ui/me_kit/me_says.dart';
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
    required this.nothing,
  });

  final Widget map;
  final DiscoveryResults results;

  /// Those of [results] that are shown.
  final List<PublicWorkspace> places;
  final PublicWorkspace? selected;
  final ValueChanged<PublicWorkspace> onSelect;
  final ValueChanged<PublicWorkspace> onOpen;
  final VoidCallback onRetry;

  /// What is said where there is no place to show: the list's own words, at the place they have in the list.
  final Widget nothing;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, media = MediaQuery.of(context);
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
          child: places.isEmpty
              ? ListView(padding: MePage.listPadding(context), children: [nothing])
              : Stack(
                  children: [
                    Positioned.fill(
                      // the cards cover the map as the bar of a phone does: it keeps its places and its credits clear of them
                      child: MediaQuery(
                        data: media.copyWith(
                          padding: media.padding + EdgeInsets.only(bottom: DirectoryCarousel.heightOf(context)),
                        ),
                        child: map,
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: SafeArea(
                        top: false,
                        child: DirectoryCarousel(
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
