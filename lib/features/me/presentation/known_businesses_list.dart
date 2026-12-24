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
import '../../../core/ui/me_kit/me_peek.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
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
    Widget note(String words, [String? key]) => Padding(
      padding: const EdgeInsets.only(top: MeSpace.s2),
      child: Text(
        words,
        key: key == null ? null : ValueKey(key),
        style: text.bodySmall?.copyWith(color: t.secondaryText),
      ),
    );
    return Padding(
      key: const ValueKey('known-businesses'),
      padding: const EdgeInsets.all(MeSpace.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.meKnownTitle,
                  style: text.titleMedium?.copyWith(color: t.text),
                ),
              ),
              HelpDot(l10n.meKnownTitle, anchor: HelpAnchor.privacyBusinessSees),
            ],
          ),
          Text(
            l10n.meKnownIntro,
            style: text.bodyMedium?.copyWith(color: t.secondaryText),
          ),
          const SizedBox(height: MeSpace.s3),
          switch (ref.watch(businessCapacitiesProvider).settledRead) {
            AsyncData(value: []) => Text(
              l10n.meKnownNone,
              key: const ValueKey('known-businesses-none'),
              style: text.bodyMedium?.copyWith(color: t.text),
            ),
            AsyncData(:final value) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final b in value) _BusinessRow(b)],
            ),
            AsyncError(:final error) => ReadFailureBanner(
              key: const ValueKey('known-businesses-unavailable'),
              error: error,
              retryKey: const ValueKey('known-businesses-retry'),
              onRetry: () => ref.invalidate(businessCapacitiesProvider),
            ),
            _ => const LoadingView(),
          },
          note(l10n.meKnownGuests, 'known-businesses-guests'),
          if (elsewhere)
            note(l10n.meKnownElsewhere, 'known-businesses-elsewhere'),
          if (onTheWay) note(l10n.meKnownOnTheWay, 'known-businesses-on-the-way'),
          note(l10n.meKnownTerms),
        ],
      ),
    );
  }
}

/// One business: its name, its capacities in words, and the way to its detail.
class _BusinessRow extends StatelessWidget {
  const _BusinessRow(this.business);

  final KnowingBusiness business;

  /// Draws the row; a tap opens the detail in the peek.
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = MeTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: MeSpace.s2),
      child: Material(
        color: t.surface,
        shape: RoundedRectangleBorder(
          borderRadius: MeRadius.cardAll,
          side: BorderSide(color: t.decorativeBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          key: ValueKey('known-business-${business.workspaceId}'),
          leading: const Icon(Icons.storefront_outlined),
          title: Text(business.name ?? l10n.meRefUnnamed),
          subtitle: Text(businessCapacitySummary(l10n, business)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => unawaited(
            MePeek.show<void>(
              context,
              builder: (_) => KnownBusinessPeek(business: business),
            ),
          ),
        ),
      ),
    );
  }
}
