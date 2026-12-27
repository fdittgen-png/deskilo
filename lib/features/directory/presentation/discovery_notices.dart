// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person has to know about a listing before they read it, over its places and never instead of them: a directory
// that did not answer, one that could not be asked, a card this version cannot read.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../domain/discovery_paging.dart';

/// What is said over [results] of [filter]; [onRetry] asks every directory again.
List<Widget> discoveryNotices(
  BuildContext context, {
  required DiscoveryResults results,
  required DiscoveryFilter filter,
  required VoidCallback onRetry,
}) {
  final l10n = context.l10n, refused = results.refused, uncovered = results.uncovered;
  return [
    // the installation does not say where the list of the others is: its own places stand below
    if (results.ownOnly)
      MeNotice(
        key: const ValueKey('directory-own-only'),
        text: l10n.discoveryOwnOnly,
        action: l10n.commonRetry,
        actionKey: const ValueKey('directory-own-only-retry'),
        onAction: onRetry,
      ),
    if (refused.isNotEmpty)
      MeNotice(
        key: const ValueKey('directory-portal-directory-unavailable'),
        text: l10n.discoveryDirectoriesDidNotAnswer(refused.length),
        action: l10n.commonRetry,
        actionKey: const ValueKey('directory-portal-directory-retry'),
        onAction: onRetry,
      ),
    // #3554 -- a source that cannot narrow by kind was not asked: its businesses are missing from this result, not absent
    // from it. #2832 -- the same for the published facts.
    if (uncovered.isNotEmpty)
      MeNotice(
        key: ValueKey(filter.hasFacets ? 'directory-facet-uncovered' : 'directory-kind-uncovered'),
        icon: Icons.info_outline_rounded,
        color: MeTokens.of(context).accent,
        text: filter.hasFacets
            ? l10n.discoveryFacetsUncovered(uncovered.length)
            : l10n.discoveryKindUncovered(uncovered.length),
      ),
    // a card this version cannot interpret is not shown; its installation is named, the rest still is
    if (results.incompatible.isNotEmpty)
      MeNotice(
        key: const ValueKey('directory-incompatible'),
        text: '${l10n.portalDirectoryIncompatible}\n${results.incompatible.join('\n')}',
      ),
  ];
}
