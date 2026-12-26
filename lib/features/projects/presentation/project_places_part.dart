// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reserving a place for a project, on the page of a project and on the page Time: the button that opens the app's booking
// page, and the bookings that stand and belong to no project yet, each with the way to link it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/open_modal.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/member_time.dart';
import '../domain/project.dart';
import '../domain/project_dates.dart';
import '../providers/project_places.dart';
import '../providers/project_providers.dart';
import 'member_time_form.dart' show memberTimeTables;
import 'member_time_words.dart';
import 'project_booking_words.dart';
import 'project_words.dart';

/// The project [p] as a place is reserved for it.
ProjectPlaceTarget projectPlaceTarget(Project p) => (id: p.id, title: p.title, starts: p.starts, ends: p.ends);

/// The project [p] of a member as a place is reserved for it.
ProjectPlaceTarget memberPlaceTarget(MemberProject p) => (id: p.id, title: p.title, starts: p.starts, ends: p.ends);

/// Whether [day], `yyyy-mm-dd`, lies in the project [target].
bool _holds(ProjectPlaceTarget target, String day) =>
    day.compareTo(target.starts) >= 0 && (target.ends == null || day.compareTo(target.ends!) <= 0);

/// How many bookings without a project stand open on the page without being asked for.
const _shownAtOnce = 3;

/// Reserving a place for one of [targets], and the bookings that could be linked to one of them. Nothing where the business
/// books no places or the person may not. On the page Time ([fromTime]) the person says which project, where there are more.
class ProjectPlacesPart extends ConsumerStatefulWidget {
  const ProjectPlacesPart({super.key, required this.targets, this.fromTime = false});

  /// The projects that take new work.
  final List<ProjectPlaceTarget> targets;
  final bool fromTime;

  @override
  ConsumerState<ProjectPlacesPart> createState() => _ProjectPlacesPartState();
}

class _ProjectPlacesPartState extends ConsumerState<ProjectPlacesPart> {
  bool _busy = false;

  /// The one of [among] the person means: asked only where there are more; null when they went back.
  Future<ProjectPlaceTarget?> _choose(List<ProjectPlaceTarget> among) async {
    if (among.length == 1) return among.single;
    return showAppDialog<ProjectPlaceTarget>(
      context: context,
      builder: (_) => ProjectPlaceChoice(among: among),
    );
  }

  /// Opens the booking page for one of [among], on [today] or on the day the project begins.
  Future<void> _reserve(ProjectPlaces places, List<ProjectPlaceTarget> among, String today) async {
    final target = await _choose(among);
    if (target == null || !mounted) return;
    final day = target.starts.compareTo(today) > 0 ? target.starts : today;
    places.reserve(context, project: target.id, day: DateTime.parse(day), fromTime: widget.fromTime);
  }

  /// Links the booking of [offer] to one of [among]; a refusal is said, and what the page shows is read again.
  Future<void> _link(ProjectPlaces places, ProjectPlaceOffer offer, List<ProjectPlaceTarget> among) async {
    if (_busy) return;
    final target = await _choose(among);
    if (target == null || !mounted) return;
    final w = ref.read(currentWorkspaceProvider).settled?.id;
    if (w == null) return;
    setState(() => _busy = true);
    final l10n = context.l10n;
    try {
      final problem = await guardSave(
        domain: 'projects',
        message: 'project booking link failed',
        action: () => ref.read(projectActionsProvider).addBooked(
          w,
          project: target.id,
          reservation: offer.booking,
          place: offer.place.isEmpty ? l10n.projectsBookingPlace : offer.place,
        ),
        problem: (e) => projectBookingFailureText(l10n, e),
      );
      if (!mounted) return;
      if (problem != null) AppSnack.error(context, problem);
      places.readAgain(ref);
      await savedTo(ref, memberTimeTables);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final places = ref.watch(projectPlacesProvider);
    final w = ref.watch(currentWorkspaceProvider).settled?.id;
    if (places == null || w == null || widget.targets.isEmpty || !places.offered(ref)) return const SizedBox.shrink();
    final l10n = context.l10n, calendar = ref.watch(businessCalendarProvider);
    final today = projectDay(projectToday(calendar, ref.watch(clockProvider).now()));
    // a project that is over takes no booking of today or later
    final running = [
      for (final t in widget.targets)
        if (t.ends == null || t.ends!.compareTo(today) >= 0) t,
    ];
    if (running.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            key: const ValueKey('project-reserve'),
            icon: const Icon(Icons.event_seat_outlined),
            label: Text(l10n.projectsReserve),
            onPressed: () => unawaited(_reserve(places, running, today)),
          ),
        ),
        AsyncReadBody<List<ProjectPlaceOffer>>.part(
          value: places.standing(ref, w),
          retryKey: const ValueKey('project-places-retry'),
          onRetry: () => places.readAgain(ref),
          data: (offers) {
            final fitting = [
              for (final offer in offers)
                if ([
                      for (final t in running)
                        if (_holds(t, projectDay(projectWall(calendar, offer.starts)))) t,
                    ]
                    case final among when among.isNotEmpty)
                  (offer: offer, among: among),
            ];
            if (fitting.isEmpty) return const SizedBox.shrink();
            // many bookings would push the work of the project off the page: they open on demand
            return ExpansionTile(
              // a key of its own in the page's storage: without it the tile reads the scroll offset of the page
              key: const PageStorageKey<String>('project-place-offers'),
              initiallyExpanded: fitting.length <= _shownAtOnce,
              tilePadding: EdgeInsets.zero,
              shape: const Border(),
              title: Text('${l10n.projectsBookingOffers} · ${fitting.length}'),
              children: [for (final (:offer, :among) in fitting) _offerCard(places, offer, among)],
            );
          },
        ),
      ],
    );
  }

  /// One booking that belongs to no project yet, with the way to link it to one of [among].
  Widget _offerCard(ProjectPlaces places, ProjectPlaceOffer offer, List<ProjectPlaceTarget> among) {
    final l10n = context.l10n, calendar = ref.watch(businessCalendarProvider);
    final span = (
      day: projectDay(projectWall(calendar, offer.starts)),
      at: offer.starts,
      minutes: offer.ends.difference(offer.starts).inMinutes,
    );
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      key: ValueKey('project-place-offer-${offer.booking}'),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(offer.place.isEmpty ? l10n.projectsBookingPlace : offer.place,
                style: Theme.of(context).textTheme.titleSmall),
            Text(memberTimeLine(l10n, appFormatOf(context), calendar, null, span)),
            TextButton(
              key: ValueKey('project-place-link-${offer.booking}'),
              onPressed: _busy ? null : () => unawaited(_link(places, offer, among)),
              child: Text(widget.fromTime ? l10n.projectsBookingLink : l10n.projectsBookingLinkHere),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks which project of [among] a place is for; closes with the one tapped.
@visibleForTesting
class ProjectPlaceChoice extends StatelessWidget {
  const ProjectPlaceChoice({super.key, required this.among});

  /// The projects that can take it.
  final List<ProjectPlaceTarget> among;

  @override
  Widget build(BuildContext context) => SimpleDialog(
    title: Text(context.l10n.projectsKindProject),
    children: [
      for (final target in among)
        SimpleDialogOption(
          key: ValueKey('project-place-target-${target.id}'),
          onPressed: () => Navigator.pop(context, target),
          child: Text(target.title),
        ),
    ],
  );
}
