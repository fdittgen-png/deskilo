// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The booking page while a place is reserved for a project: one line above it says for which project, and the booking that
// is made there becomes an event of it. The page and its rules are its own; nothing of the booking depends on what comes
// after it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/realtime/saved_to.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/trace/guarded.dart';
import '../../core/trace/trace_logger.dart';
import '../../features/plan/providers/floor_plan_providers.dart' show targetNamesProvider;
import '../../features/projects/application/project_refusal.dart' show ProjectBookingRefusal;
import '../../features/projects/presentation/project_booking_words.dart';
import '../../features/projects/providers/member_time_providers.dart';
import '../../features/projects/providers/project_providers.dart';
import '../../features/reservations/providers/booking_made_provider.dart';
import '../../features/reservations/providers/reservation_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../projects_calendar.dart' show seesOwnProjectTime, seesProjectBook;
import 'project_places_wiring.dart' show mayBookPlaces;
import 'project_reserve_ask.dart';

/// How far a place reserved for a project is.
enum _Stage {
  /// Nothing was booked yet.
  open,

  /// The event of the booking is being filed.
  filing,

  /// The booking waits for a decision, and no event is filed.
  waits,

  /// Several bookings were made at once, and the person links them.
  several,

  /// The booking stands and its event was not filed.
  kept,

  /// The person books without the project, or the event was filed: nothing is said or done any more.
  over,
}

/// The booking page [child] with the line for the project of [ask] above it.
class ReserveForProject extends ConsumerStatefulWidget {
  const ReserveForProject({super.key, required this.ask, required this.child});

  final ProjectReserveAsk ask;
  final Widget child;

  @override
  ConsumerState<ReserveForProject> createState() => _ReserveForProjectState();
}

class _ReserveForProjectState extends ConsumerState<ReserveForProject> {
  _Stage _stage = _Stage.open;

  /// The booking whose event was not filed, and why.
  String? _booking, _problem;

  /// Whether the person is on this very page: it stays in its place in the app while they are on another one, and a booking
  /// made there is none for this project.
  bool get _here => widget.ask.same(ProjectReserveAsk.of(GoRouter.of(context).routeInformationProvider.value.uri));

  /// Takes the booking that was [made] on this page to the project.
  void _made(BookingMade? made) {
    if (made == null || !_here || _stage == _Stage.over || _stage == _Stage.filing) return;
    final id = made.id;
    if (id == null) return setState(() => _stage = _Stage.several);
    unawaited(_file(id));
  }

  /// The name of the place of [booking]; empty when it cannot be read, which keeps no event from being filed.
  Future<String> _placeOf(String booking) async {
    try {
      final names = ref.read(targetNamesProvider.future);
      final kept = await ref.read(reservationRepositoryProvider).fetchById(booking);
      return kept?.spaceNameFrom(await names) ?? '';
    } on Object catch (e, st) {
      TraceLogger.instance.warn('projects', 'place of a booking unread', error: e, stackTrace: st);
      return '';
    }
  }

  /// Files the event of [booking] and goes back to where the person came from. Asked again it makes no second event. When it
  /// fails, the booking stands and the line says so.
  Future<void> _file(String booking) async {
    final w = ref.read(currentWorkspaceProvider).value?.id;
    if (w == null) return;
    setState(() {
      _stage = _Stage.filing;
      _booking = booking;
    });
    final l10n = context.l10n, actions = ref.read(projectActionsProvider);
    final saves = SavedTables(ref, const ['project_entries', 'events']);
    final place = await _placeOf(booking);
    ProjectBookingRefusal? refused;
    final problem = await guardSave(
      domain: 'projects',
      message: 'project booking file failed',
      saves: saves,
      action: () => actions.addBooked(
        w,
        project: widget.ask.project,
        reservation: booking,
        place: place.isEmpty ? l10n.projectsBookingPlace : place,
      ),
      problem: (e) {
        refused = ProjectBookingRefusal.of(e);
        return projectBookingFailureText(l10n, e);
      },
    );
    if (!mounted) return;
    setState(() {
      _problem = problem;
      _stage = switch (problem) {
        null => _Stage.over,
        _ when refused == ProjectBookingRefusal.undecided => _Stage.waits,
        _ => _Stage.kept,
      };
    });
    if (_stage == _Stage.over && _here) context.go(widget.ask.back);
  }

  /// The title of the project as far as it was read; no line at all for a project the person does not have.
  ({bool known, String? title}) _project() {
    final w = ref.watch(currentWorkspaceProvider).value?.id, id = widget.ask.project;
    if (w == null || !mayBookPlaces(ref)) return (known: false, title: null);
    if (seesProjectBook(ref)) {
      final book = ref.watch(projectListProvider(w)).value, project = book?.project(id);
      return (known: book == null || project != null, title: project?.title);
    }
    if (!seesOwnProjectTime(ref)) return (known: false, title: null);
    final book = ref.watch(memberTimeProvider(w)).value, project = book?.project(id);
    return (known: book == null || project != null, title: project?.title);
  }

  @override
  Widget build(BuildContext context) {
    final (:known, :title) = _project();
    ref.listen(bookingsMadeProvider, (_, made) {
      if (known) _made(made);
    });
    final shown = known && _stage != _Stage.over;
    // one tree with and without the line: the page keeps the day and the hours the person chose
    return Column(
      children: [
        if (shown) SafeArea(bottom: false, child: _line(title)),
        Expanded(
          key: const ValueKey('project-reserve-page'),
          child: MediaQuery.removePadding(context: context, removeTop: shown, child: widget.child),
        ),
      ],
    );
  }

  /// What the line says at this stage of the project called [title], and what can be done.
  Widget _line(String? title) {
    final l10n = context.l10n, scheme = Theme.of(context).colorScheme;
    return Material(
      key: const ValueKey('project-reserve-line'),
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(switch (_stage) {
                _Stage.waits => l10n.projectsReserveWaits,
                _Stage.several => l10n.projectsReserveSeries,
                _Stage.kept => l10n.projectsReserveKept(_problem ?? ''),
                _ => l10n.projectsReserveFor(title ?? l10n.projectsKindProject),
              }, style: TextStyle(color: scheme.onSecondaryContainer)),
            ),
            if (_stage == _Stage.filing) const SizedBox.square(dimension: 24, child: CircularProgressIndicator()),
            if (_stage == _Stage.open)
              TextButton(
                key: const ValueKey('project-reserve-leave'),
                onPressed: () => setState(() => _stage = _Stage.over),
                child: Text(l10n.projectsReserveLeave),
              ),
            if (_stage == _Stage.kept)
              TextButton(
                key: const ValueKey('project-reserve-retry'),
                onPressed: () => unawaited(_file(_booking!)),
                child: Text(l10n.commonRetry),
              ),
            if (_stage == _Stage.waits || _stage == _Stage.several || _stage == _Stage.kept)
              TextButton(
                key: const ValueKey('project-reserve-back'),
                onPressed: () => context.go(widget.ask.back),
                child: Text(widget.ask.fromTime ? l10n.projectsKindTime : title ?? l10n.projectsKindProject),
              ),
          ],
        ),
      ),
    );
  }
}
