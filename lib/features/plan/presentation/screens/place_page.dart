// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of one place, a site, a floor, a room, a table or a meeting room: the way down to it, what it is used for, what
// comes next in it, and the forms that put it to one more use. It knows no other feature: the app gives each part for the
// person looking on, and the page follows when their rights, the functions or the business change.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/place_seams.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/places/plan_places.dart';
import '../../../../core/places/plan_places_provider.dart';
import '../../../../core/state/kept_unless_refused.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../../core/ui/place_choice/place_words.dart';
import '../../../../core/ui/place_use_line.dart';

/// How many of the next bookings and classes the page names.
const int _nextShown = 5;

/// Whether [place] has a page: a chair and a parking space have none.
bool _hasPage(PlanPlace place) => place.kind != PlaceKind.unknown && (place.kind != PlaceKind.seat || place.isMeetingRoom);

/// The page of the place [place].
class PlacePage extends ConsumerWidget {
  const PlacePage({required this.place, super.key});

  final PlaceRef place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = keptUnlessRefused(ref.watch(planPlacesProvider));
    final at = switch (read.value?[place]) {
      final found? when _hasPage(found) => found,
      _ => null,
    };
    return Scaffold(
      appBar: pageBar(
        context,
        title: at?.name ?? l10n.placePageTitle,
        actions: [HelpDot(l10n.placePageTitle, anchor: HelpAnchor.spacePlacePage)],
      ),
      body: AsyncReadBody<PlanPlaces>(
        value: read,
        onRetry: () => ref.invalidate(planPlacesProvider),
        data: (plan) => at == null
            // the same words for a place that is gone and for one that is not open to this person
            ? EmptyState(key: const ValueKey('place-page-none'), icon: Icons.place_outlined, title: l10n.placePageNone)
            : _Parts(plan: plan, place: at),
      ),
    );
  }
}

/// The parts of the page, one under the other: a part this person has nothing of is not named.
class _Parts extends ConsumerWidget {
  const _Parts({required this.plan, required this.place});

  final PlanPlaces plan;
  final PlanPlace place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final uses = ref.watch(placeUsesProvider);
    final sources = ref.watch(placeNextSourcesProvider);
    final adds = [
      for (final add in ref.watch(placeUseAddsProvider))
        if (add.offers(place)) add,
    ];
    return SectionedPage(
      key: ValueKey('place-page-${place.id}'),
      id: 'place',
      header: [
        _WayDown(plan: plan, place: place),
        if (place.kind == PlaceKind.site && ref.watch(siteFiguresWayProvider))
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('place-site-figures'),
              icon: const Icon(Icons.compare_arrows),
              label: Text(l10n.siteFiguresCompare),
              onPressed: () => unawaited(context.push(Routes.siteFigures)),
            ),
          ),
      ],
      sections: [
        PageSection(id: 'uses', title: l10n.placePageUses, padded: true, children: [_Uses(uses: uses, place: place.ref)]),
        if (sources.isNotEmpty)
          PageSection(
            id: 'next',
            title: l10n.placePageNext,
            padded: true,
            children: [_Next(sources: sources, plan: plan, place: place)],
          ),
        if (adds.isNotEmpty)
          PageSection(id: 'more', title: l10n.placePageMore, padded: true, children: [_More(adds: adds, place: place)]),
      ],
    );
  }
}

/// What kind of place it is, and the places it is part of from the site down, each leading to its own page.
class _WayDown extends StatelessWidget {
  const _WayDown({required this.plan, required this.place});

  final PlanPlaces plan;
  final PlanPlace place;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyLarge;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final up in plan.above(place).toList().reversed) ...[
          TextButton(
            key: ValueKey('place-up-${up.id}'),
            onPressed: () => unawaited(context.push(Routes.place(up.kind.name, up.id))),
            child: Text(up.name),
          ),
          ExcludeSemantics(child: Text(PlanPlaces.pathMark, style: style)),
        ],
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Text(placeWord(context.l10n, place), style: style),
        ),
      ],
    );
  }
}

/// What the place is used for, one line for each use this person may read.
class _Uses extends ConsumerWidget {
  const _Uses({required this.uses, required this.place});

  final Map<PlaceUseKind, PlaceUse> uses;
  final PlaceRef place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reads = [for (final use in uses.values) keptUnlessRefused(ref.watch(use.said(place)))];
    final waits = reads.any((read) => read.isLoading && !read.hasValue);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final kind in PlaceUseKind.values.where(uses.containsKey))
          PlaceUseLine(key: ValueKey('place-use-${kind.name}'), kind: kind, place: place),
        if (waits)
          const LinearProgressIndicator()
        else if (reads.every((read) => read.hasValue && read.value == null))
          // never "not used": a use this person may not read is not denied
          Text(context.l10n.placePageNothing, key: const ValueKey('place-page-nothing')),
      ],
    );
  }
}

/// The next bookings and classes, for whoever may read them.
class _Next extends ConsumerWidget {
  const _Next({required this.sources, required this.plan, required this.place});

  final List<PlaceNextSource> sources;
  final PlanPlaces plan;
  final PlanPlace place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reads = [for (final source in sources) (source: source, read: keptUnlessRefused(ref.watch(source.read(place.ref))))];
    final next = [for (final (source: _, :read) in reads) ...?read.value]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final one in next.take(_nextShown)) _line(context, one),
        for (final (:source, :read) in reads)
          if (read.hasError && !read.hasValue)
            ReadFailureBanner(
              error: read.error!,
              retryKey: ValueKey('place-next-again-${source.name}'),
              onRetry: () => source.again(ref),
            ),
        if (reads.any((r) => r.read.isLoading && !r.read.hasValue))
          const LinearProgressIndicator()
        else if (next.isEmpty && reads.every((r) => r.read.hasValue))
          Text(context.l10n.placePageNextNone, key: const ValueKey('place-page-next-none')),
      ],
    );
  }

  /// One of the next: when, what, and where it is at another place than this one.
  Widget _line(BuildContext context, PlaceNext one) {
    final open = one.open;
    final where = one.at == place.ref ? null : plan[one.at]?.name;
    return ListTile(
      key: ValueKey('place-next-${one.id}'),
      contentPadding: EdgeInsets.zero,
      title: Text(one.title(context)),
      subtitle: Text([one.when(context), ?where].join(' · ')),
      trailing: open == null ? null : const Icon(Icons.chevron_right),
      onTap: open == null ? null : () => open(context),
    );
  }
}

/// The forms that put the place to one more use.
class _More extends ConsumerWidget {
  const _More({required this.adds, required this.place});

  final List<PlaceUseAdd> adds;
  final PlanPlace place;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Wrap(
    spacing: AppSpacing.sm,
    runSpacing: AppSpacing.sm,
    children: [
      for (final add in adds)
        OutlinedButton.icon(
          key: ValueKey('place-add-${add.name}'),
          icon: Icon(add.icon),
          label: Text(add.label(context.l10n)),
          onPressed: () => unawaited(add.open(context, ref, place)),
        ),
    ],
  );
}
