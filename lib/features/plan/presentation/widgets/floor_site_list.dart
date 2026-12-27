// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The floors of the plan with the site each belongs to: chosen here from a day on, with the sites it had before below it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/place_seams.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../domain/floor_sites.dart';
import '../../domain/level.dart';
import '../../providers/floor_plan_providers.dart';
import 'floor_site_move.dart';

/// The levels, each with the site it stands at: picked here, a level with no site of its own is at the default one.
class FloorSiteList extends ConsumerWidget {
  const FloorSiteList({super.key, required this.sites});

  /// The sites of the business, the default one among them.
  final List<FloorSiteChoice> sites;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = ref.watch(levelsProvider);
    if (read case AsyncError(:final error)) {
      // a failed levels read says so, with Try again; it never reads as "no level to place"
      return ReadFailureBanner(
        key: const ValueKey('sites-levels-failed'),
        error: error,
        onRetry: () => ref.invalidate(levelsProvider),
      );
    }
    final daysRead = ref.watch(floorSitesProvider);
    if (daysRead case AsyncError(:final error)) {
      // without the days no floor is moved: the form could not say from when a move may count
      return ReadFailureBanner(
        key: const ValueKey('sites-days-failed'),
        error: error,
        onRetry: () => ref.invalidate(floorSitesProvider),
      );
    }
    final days = daysRead.value;
    final levels = read.value;
    if (levels == null || levels.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('sites-levels'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.md),
        Text(l10n.sitesLevels, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: AppSpacing.sm),
        for (final level in levels) ..._level(context, ref, level, days),
      ],
    );
  }

  /// One floor with the choice of its site, and below it the sites it had. Without [days] nothing can be chosen yet.
  List<Widget> _level(BuildContext context, WidgetRef ref, Level level, FloorSites? days) => [
    Padding(
      key: ValueKey('site-level-${level.id}'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      // beside each other where both fit, else the choice below the name: a long name of a site never squeezes the floor's
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.md,
        children: [
          Text(level.name, style: Theme.of(context).textTheme.bodyLarge),
          AppCompactDropdown<String>(
            key: ValueKey('site-level-pick-${level.id}'),
            semanticLabel: level.name,
            value: _named(level),
            items: [for (final s in sites) (s.isDefault ? '' : s.id, s.name)],
            onChanged: days == null ? null : (v) => _move(context, ref, level, v, days),
          ),
        ],
      ),
    ),
    if (days != null) _EarlierSites(levelId: level.id, days: days),
  ];

  /// The site [level] names itself, empty for the default one.
  String _named(Level level) => sites.any((s) => s.id == level.siteId && !s.isDefault) ? level.siteId! : '';

  /// Asks from when [level] belongs to the site [picked], empty for the default one, and moves it.
  Future<void> _move(BuildContext context, WidgetRef ref, Level level, String picked, FloorSites days) async {
    final site = sites.where((s) => picked.isEmpty ? s.isDefault : s.id == picked).firstOrNull;
    if (picked == _named(level) || site == null) return;
    final moved = await showFloorSiteMove(
      context,
      level: level,
      siteName: site.name,
      days: days,
      wordsOf: ref.read(floorMoveRefusalProvider),
      move: (from) => ref.read(floorSiteCommandsProvider).move(level.id, picked.isEmpty ? null : picked, from: from),
    );
    if (!moved || !context.mounted) return;
    await savedTo(ref, const ['levels']);
  }
}

/// The sites a floor had before, each with its days, the newest first; nothing for a floor that never moved.
class _EarlierSites extends StatelessWidget {
  const _EarlierSites({required this.levelId, required this.days});

  final String levelId;
  final FloorSites days;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, format = appFormatOf(context);
    final earlier = days.earlier(levelId);
    if (earlier.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        key: ValueKey('floor-earlier-$levelId'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.floorSiteEarlier, style: Theme.of(context).textTheme.labelMedium),
          for (final span in earlier) ...[
            Text(
              span.from == null
                  ? l10n.floorSiteUntil(span.name, format.calendarDay(span.to!))
                  : l10n.floorSiteBetween(span.name, format.calendarDay(span.from!), format.calendarDay(span.to!)),
            ),
            // a first site that was taken over is what is known, not what was
            if (span.takenOver case final known?)
              Text(l10n.floorSiteKnownFrom(format.calendarDay(known)), style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}
