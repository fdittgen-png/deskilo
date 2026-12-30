// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The businesses in which something waits for the person, under "Needs you" on Me: one row per business and side, with
// how many things wait and since when. "Open" goes to that business's own list of what needs the person; nothing is
// decided from here. A business that could not be read is said beside the others.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/shell/space_entry.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/me_kit/me_business_date.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_item_keys.dart';
import '../../../core/ui/me_kit/me_stagger.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/presentation/widgets/workspace_avatar.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/my_waiting.dart';
import '../domain/space_pairs.dart';
import '../providers/my_waiting_provider.dart';
import '../providers/space_prefs_provider.dart';
import 'me_needs_actions.dart';
import 'personal_overview_sections.dart';

/// What "Needs you" adds for the person's businesses: how its read stands, none for a person with one business, and its
/// lines.
typedef MeNeedsBusinesses = ({AsyncValue<Object?>? read, List<Widget> Function(int after) lines});

/// Reads the businesses for "Needs you". The lines are asked for with the number of rows that stand before them, so
/// that they arrive in turn.
MeNeedsBusinesses meNeedsBusinessesOf(BuildContext context, WidgetRef ref) {
  final l10n = context.l10n;
  final workspaces = ref.watch(myWorkspacesProvider).value ?? const <Workspace>[]; // empty-ok: My places says it
  if (pairSides(workspaces).length < 2) return (read: null, lines: (_) => const []);
  final read = ref.watch(myWaitingProvider);
  void again() => ref.invalidate(myWaitingProvider);
  // #4414 kept: one line among the sources of "Needs you", which says it with its own Try again
  final failed = read.hasError && !read.isLoading;
  final (:rows, :unread) = waitingBusinesses(read.value ?? const [], workspaces); // empty-ok: said as unread below
  return (
    read: read,
    lines: (after) => [
      if (failed)
        SourceUnavailable(
          key: const ValueKey('me-needs-businesses-unavailable'),
          text: l10n.meNeedsBusinessesUnavailable,
          onRetry: again,
        )
      else if (unread.isNotEmpty)
        SourceUnavailable(
          key: const ValueKey('me-needs-businesses-partial'),
          text: l10n.meNeedsBusinessesPartial(unread.length, unread.first.name),
          onRetry: again,
        ),
      for (final (i, row) in rows.indexed)
        MeStagger(
          key: ValueKey('me-stagger-business-${row.business.id}'),
          index: after + i,
          child: _BusinessRow(row: row),
        ),
    ],
  );
}

/// One business: its name, how many things wait there and since when, and the way in.
class _BusinessRow extends ConsumerWidget {
  const _BusinessRow({required this.row});

  final WaitingBusiness row;

  /// Opens the business, on this very side, at [location], or else on its list of what needs the person. One that keeps no
  /// such list opens where it always does.
  void _open(BuildContext context, WidgetRef ref, [String? location]) {
    final business = row.business;
    final features = effectiveFeatures(
      resolveEnabledFeatures(business.featureFlags),
      country: business.countryCode,
    );
    unawaited(
      ref.read(spacePrefsProvider.notifier).touch(spaceRowKeyOf(business), ref.read(realClockProvider).now()),
    );
    unawaited(
      enterSpace(
        context,
        ref,
        business,
        recordLocation: location ?? (features.contains(WorkspaceFeature.decisionSurface) ? Routes.attention : null),
      ),
    );
  }

  /// "since yesterday", or since the day it was; null when the server gave no time.
  String? _since(BuildContext context, WidgetRef ref, DateTime? since) {
    if (since == null) return null;
    final l10n = context.l10n;
    final format = ref.watch(personalFormatProvider);
    DateTime dayOf(DateTime instant) {
      final wall = format.wall(instant);
      return DateTime.utc(wall.year, wall.month, wall.day);
    }

    return switch (dayOf(ref.watch(nowOfProvider)(row.business.id)).difference(dayOf(since)).inDays) {
      <= 0 => l10n.meNeedsBusinessesToday,
      1 => l10n.meNeedsBusinessesYesterday,
      _ => l10n.meNeedsBusinessesSince(format.date(since)),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final business = row.business;
    final waiting = row.waiting;
    final words = [
      if (!business.env.isProduction) l10n.meTestBusiness,
      ?businessDateWords(ref, l10n, ref.watch(personalFormatProvider), business.id),
      if (waiting.rest > 0) ...[l10n.meNeedsBusinessesCount(waiting.rest), ?_since(context, ref, waiting.restSince)],
    ];
    void open() => _open(context, ref);
    final hue = MeTokens.of(context).sourceHueOf(business.id);
    return MeItemKeys(
      acts: {MeItemAct.main: open},
      child: MeEntry(
        key: ValueKey('me-needs-business-${business.id}'),
        title: business.name,
        hue: hue,
        face: WorkspaceAvatar(workspace: business),
        lines: [
          if (words.isNotEmpty) Text(words.join(' · ')),
          for (final part in waiting.otherServers)
            MeLineAct(
              [_partText(l10n, part), ?_since(context, ref, part.since)].join(' · '),
              key: ValueKey('me-needs-business-${part.part.name}-${business.id}'),
              onPressed: () => _open(context, ref, otherServersAddress(part)),
            ),
        ],
        button: MeNeedsVerb(
          buttonKey: ValueKey('me-needs-business-open-${business.id}'),
          label: l10n.meNeedsVerbOpen,
          onPressed: open,
        ),
        onTap: open,
      ),
    );
  }
}

/// How many of [waiting] there are, and what is to be done for them.
String _partText(AppLocalizations l10n, OtherServersWaiting waiting) => switch (waiting.part) {
  OtherServersPart.agree => l10n.meNeedsServersAgree(waiting.count),
  OtherServersPart.messages => l10n.meNeedsServersMessages(waiting.count),
  OtherServersPart.orders => l10n.meNeedsServersOrders(waiting.count),
};

/// Where [waiting] is acted on: the one record it is about, else the list of its side; null when it is on both sides, which the
/// business's own list of what needs the person shows together.
@visibleForTesting
String? otherServersAddress(OtherServersWaiting waiting) => switch ((waiting.part, waiting.side, waiting.record)) {
  (_, null, _) => null,
  (OtherServersPart.orders, OtherServersSide.buyer, final id?) => Routes.purchaseOrder(id),
  (OtherServersPart.orders, OtherServersSide.buyer, null) => '/money/purchase-orders',
  (OtherServersPart.orders, OtherServersSide.seller, final id?) => Routes.moneyOrder(id),
  (OtherServersPart.orders, OtherServersSide.seller, null) => Routes.moneyOrders,
  (_, OtherServersSide.buyer, final id?) => '/money/suppliers/${Uri.encodeComponent(id)}',
  (_, OtherServersSide.buyer, null) => '/money/suppliers',
  (_, OtherServersSide.seller, final id?) => Routes.moneyCustomer(id),
  (_, OtherServersSide.seller, null) => Routes.moneyCustomers,
};
