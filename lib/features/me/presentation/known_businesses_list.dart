// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me › Who sees me: the businesses that know the person, one row each with its capacities in words; a row opens the
// detail in Me's peek. One read answers the whole list. What the list cannot know stands under it: a booking made as a
// guest without signing in, and the other installations the person connected.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/connected_installation_providers.dart';
import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/loading_view.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_peek.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../workspace/presentation/widgets/workspace_avatar.dart';
import '../domain/business_capacities.dart';
import '../domain/personal_workspace_refs.dart';
import '../providers/business_capacities_provider.dart';
import '../providers/me_providers.dart';
import 'business_capacity_words.dart';
import 'known_business_peek.dart';

/// The section: its title, the rows or why there are none, and what the list leaves out.
class KnownBusinessesList extends ConsumerWidget {
  const KnownBusinessesList({super.key});

  /// Draws the section over the one read of the list.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final t = MeTokens.of(context);
    final text = Theme.of(context).textTheme;
    // An unread list of the others counts as "there may be some": the note only says what is not known here.
    final elsewhere = switch (ref.watch(connectedSourcesProvider).settledRead) {
      AsyncData(:final value) => value.isNotEmpty,
      AsyncLoading() => false,
      _ => true,
    };
    // Said only while such a request is known: an unread list of references claims nothing about it.
    final onTheWay =
        ref.watch(personalWorkspaceRefsProvider).settled?.refs.any(
          (r) => !r.hostedHere && r.status == RefStatus.pending,
        ) ??
        false;
    Widget quiet(String words, [String? key]) => Padding(
      padding: const EdgeInsets.only(left: MeSpace.s4, right: MeSpace.s4, bottom: MeSpace.s2),
      child: Text(
        words,
        key: key == null ? null : ValueKey(key),
        style: text.bodySmall?.copyWith(color: t.secondaryText),
      ),
    );
    return Column(
      key: const ValueKey('known-businesses'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeHeading(l10n.meKnownTitle, end: HelpDot(l10n.meKnownTitle, anchor: HelpAnchor.privacyBusinessSees)),
        quiet(l10n.meKnownIntro),
        switch (ref.watch(businessCapacitiesProvider).settledRead) {
          AsyncData(value: []) => Padding(
            padding: const EdgeInsets.only(left: MeSpace.s4, right: MeSpace.s4, bottom: MeSpace.s2),
            child: Text(
              l10n.meKnownNone,
              key: const ValueKey('known-businesses-none'),
              style: text.bodyMedium?.copyWith(color: t.text),
            ),
          ),
          AsyncData(:final value) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final business in value) _entry(context, business)],
          ),
          AsyncError(:final error) => ReadFailureBanner(
            key: const ValueKey('known-businesses-unavailable'),
            error: error,
            retryKey: const ValueKey('known-businesses-retry'),
            onRetry: () => ref.invalidate(businessCapacitiesProvider),
          ),
          _ => const LoadingView(),
        },
        const SizedBox(height: MeSpace.s2),
        quiet(l10n.meKnownGuests, 'known-businesses-guests'),
        if (elsewhere) quiet(l10n.meKnownElsewhere, 'known-businesses-elsewhere'),
        if (onTheWay) quiet(l10n.meKnownOnTheWay, 'known-businesses-on-the-way'),
        quiet(l10n.meKnownTerms),
      ],
    );
  }

  /// One business in its own colour: its name and its capacities in words; a tap opens the detail in the peek.
  Widget _entry(BuildContext context, KnowingBusiness business) {
    final l10n = context.l10n, name = business.name ?? l10n.meRefUnnamed;
    final hue = MeTokens.of(context).sourceHueOf(business.workspaceId);
    return MeEntry(
      key: ValueKey('known-business-${business.workspaceId}'),
      title: name,
      hue: hue,
      face: BusinessFace(id: business.workspaceId, name: name, here: false),
      lines: [Text(businessCapacitySummary(l10n, business))],
      onTap: () => unawaited(
        MePeek.show<void>(context, builder: (_) => KnownBusinessPeek(business: business)),
      ),
    );
  }
}
