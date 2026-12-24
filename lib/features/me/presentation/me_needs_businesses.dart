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
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/kit/tile_row.dart';
import '../../../core/ui/me_kit/me_item_keys.dart';
import '../../../core/ui/me_kit/me_stagger.dart';
import '../../workspace/domain/workspace.dart';
import '../../workspace/domain/workspace_feature.dart';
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

  /// Opens the business on its list of what needs the person, on this very side. One that keeps no such list opens
  /// where it always does.
  void _open(BuildContext context, WidgetRef ref) {
    final business = row.business;
    final features = effectiveFeatures(
      resolveEnabledFeatures(business.featureFlags),
      country: business.countryCode,
    );
    unawaited(
      ref.read(spacePrefsProvider.notifier).touch(spaceRowKeyOf(business), ref.read(clockProvider).now()),
    );
    unawaited(
      enterSpace(
        context,
        ref,
        business,
        recordLocation: features.contains(WorkspaceFeature.decisionSurface) ? Routes.attention : null,
      ),
    );
  }

  /// "since yesterday", or since the day it was; null when the server gave no time.
  String? _since(BuildContext context, WidgetRef ref) {
    final since = row.waiting.since;
    if (since == null) return null;
    final l10n = context.l10n;
    final format = ref.watch(personalFormatProvider);
    DateTime dayOf(DateTime instant) {
      final wall = format.wall(instant);
      return DateTime.utc(wall.year, wall.month, wall.day);
    }

    return switch (dayOf(ref.watch(clockProvider).now()).difference(dayOf(since)).inDays) {
      <= 0 => l10n.meNeedsBusinessesToday,
      1 => l10n.meNeedsBusinessesYesterday,
      _ => l10n.meNeedsBusinessesSince(format.date(since)),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final business = row.business;
    final words = [
      if (!business.env.isProduction) l10n.meTestBusiness,
      l10n.meNeedsBusinessesCount(row.waiting.count),
      ?_since(context, ref),
    ];
    void open() => _open(context, ref);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: MeItemKeys(
        acts: {MeItemAct.main: open},
        child: TileRow(
          key: ValueKey('me-needs-business-${business.id}'),
          leading: const Icon(Icons.storefront_outlined),
          title: business.name,
          subtitle: words.join(' · '),
          semanticLabel: [business.name, ...words].join('. '),
          trailing: MeNeedsVerb(
            buttonKey: ValueKey('me-needs-business-open-${business.id}'),
            label: l10n.meNeedsVerbOpen,
            onPressed: open,
          ),
          onTap: open,
        ),
      ),
    );
  }
}
