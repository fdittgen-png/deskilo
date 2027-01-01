// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is said after a class got other usual places or another kind of room: how many of its planned times still to come
// keep the old ones, which of them stay since more people booked than fit, and, for whoever plans the classes, a button
// that brings the others along in one publication of the planner. Nothing changes without that press.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/backend/connection_outcome.dart' show leftOutcomeUnknown;
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/routes.dart';
import '../../core/time/business_calendar.dart';
import '../../core/time/clock.dart';
import '../../core/time/workspace_calendar.dart';
import '../../core/trace/guarded.dart';
import '../../core/trace/refusal_text.dart';
import '../../core/trace/trace_logger.dart';
import '../../core/ui/app_snack.dart';
import '../../core/ui/dropdown_field.dart';
import '../../core/ui/form_kit.dart';
import '../../features/money/domain/service_item.dart';
import '../../features/sessions/application/class_left_alone_commands.dart';
import '../../features/sessions/domain/class_left_alone.dart';
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/providers/session_course_providers.dart';
import '../../features/sessions/providers/session_plan_providers.dart';
import '../../features/sessions/providers/session_providers.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../../l10n/app_localizations.dart';
import 'class_published.dart';
import 'class_words.dart';

/// Reads which planned times keep what the class was [before] it was saved as [after], and opens the sheet about them;
/// nothing where there is none. Whoever may not plan classes reads the number alone.
Future<void> offerTimesLeftAlone(
  BuildContext context,
  WidgetRef ref, {
  required String workspaceId,
  required ServiceItem before,
  required ServiceItem after,
}) async {
  final calendar = ref.read(businessCalendarProvider);
  final change = ClassChange.between(
    after.id,
    placesBefore: before.session.usualCapacity,
    placesNow: after.session.usualCapacity,
    roomKindBefore: before.session.roomKind,
    roomKindNow: after.session.roomKind,
  );
  if (change == null || calendar == null) return;
  final plans = ref.read(myPermissionsProvider).contains(WorkspacePermission.manageServices);
  final form = _TimesFollowForm(
    workspaceId: workspaceId,
    service: after.name,
    change: change,
    calendar: calendar,
    plans: plans,
    // a form of its own for each change: a lost answer is asked for again from the same sheet only
    commands: ClassLeftAloneCommands(
      sessions: ref.read(sessionPlanReaderProvider),
      timetable: ref.read(sessionTimetableRepositoryProvider),
      resources: ref.read(sessionResourceRepositoryProvider),
      drafts: ref.read(sessionChangeSetPortProvider),
      now: ref.read(clockProvider).now,
    ),
    container: ProviderScope.containerOf(context, listen: false),
  );
  final read = await guardRead<bool>(
    domain: 'sessions',
    message: 'the planned times of a changed class could not be read',
    read: form.read,
    fallback: (_) => false,
  );
  if (!context.mounted) return;
  if (!read) {
    if (plans) AppSnack.error(context, context.l10n.classFollowUnread(after.name));
    return;
  }
  if (form.left.times.isEmpty) return;
  final l10n = context.l10n;
  final followed = await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.classFollowTitle(form.service),
      submitKey: const ValueKey('class-follow-act'),
      submitLabel: form.actLabel(l10n),
      submitLabelNow: () => form.actLabel(l10n),
      validate: () => {if (form.left.needsRoom && form._roomId == null) 'room': l10n.classFollowRoomMissing},
      onSubmit: () => form._follow(l10n),
      remedy: () => form._stands ? form._wayToPlanner(ref, l10n) : null,
      builder: form._content,
    ),
  );
  if (followed && context.mounted) await form.sayDone(context);
}

/// What the sheet knows of the planned times, and what its button does.
class _TimesFollowForm {
  _TimesFollowForm({
    required this.workspaceId,
    required this.service,
    required this.change,
    required this.calendar,
    required this.plans,
    required this.commands,
    required this.container,
  });

  final String workspaceId;

  /// The name of the class.
  final String service;
  final ClassChange change;
  final WorkspaceCalendar calendar;

  /// Whether the person may plan classes: only then is there something to press.
  final bool plans;
  final ClassLeftAloneCommands commands;

  /// Where what the planner shows is read again, also once the sheet is gone.
  final ProviderContainer container;

  /// The times as the server answered last, and the rooms they can go to.
  ClassLeftAlone left = const ClassLeftAlone();
  List<SessionRoom> _rooms = const [];

  /// The room chosen; the only one there is needs no choice.
  String? _roomId;

  /// Whether the changes may wait in the planner after the last press.
  bool _stands = false;

  /// What the last press did.
  ClassFollowed? _done;

  /// Whether the button has something to do.
  bool get _canAct => plans && left.following > 0 && !(left.needsRoom && _rooms.isEmpty);

  /// What the button says; null where there is nothing to press.
  String? actLabel(AppLocalizations l10n) => _canAct ? l10n.classFollowAct(left.following) : null;

  /// Reads the times and the rooms as they are now; true once they are known.
  Future<bool> read() async {
    final (left: now, :rooms) = await commands.read(workspaceId, change, calendar);
    left = now;
    _rooms = rooms;
    if (rooms.length == 1) _roomId = rooms.single.id;
    return true;
  }

  /// The number, what changed, who stays, the room to choose and what the press does.
  List<Widget> _content(BuildContext context, VoidCallback refresh) {
    final l10n = context.l10n, words = _words(context);
    return [
      Text(l10n.classFollowCount(left.times.length), key: const ValueKey('class-follow-count')),
      if (change.placesNow case final now?) Text(l10n.classFollowPlaces('${change.placesBefore}', '$now')),
      if (change.roomKindNow case final kind?) Text(l10n.classFollowRoomKind(kind)),
      if (plans && left.staying.isNotEmpty) _staying(l10n, words),
      if (_canAct && left.needsRoom)
        AppDropdownField<String>(
          key: const ValueKey('class-follow-room'),
          fieldKey: 'room',
          label: l10n.classFollowRoom,
          value: _roomId,
          items: [for (final r in _rooms) (r.id, l10n.classFollowRoomChoice(r.name, r.capacity))],
          onChanged: (id) {
            _roomId = id;
            refresh();
          },
        ),
      if (_canAct)
        Text(
          left.needsRoom ? l10n.classFollowTells : l10n.classFollowTellsNobody,
          key: const ValueKey('class-follow-tells'),
        )
      else if (plans && left.needsRoom)
        Text(l10n.classFollowNoRoom, key: const ValueKey('class-follow-no-room')),
    ];
  }

  /// The times that stay, each by its day, its hour and the places taken.
  Widget _staying(AppLocalizations l10n, ClassWords words) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(l10n.classFollowStaying(left.staying.length)),
      for (final (i, session) in left.staying.indexed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_busy_outlined),
          title: Text(
            l10n.classFollowStayingRow(_when(words, session), session.placesTaken),
            key: ValueKey('class-follow-staying-$i'),
          ),
        ),
    ],
  );

  /// The day and the hour of [session] on the business's clock.
  String _when(ClassWords words, PlannedSession session) {
    final wall = calendar.wall(session.startsAt);
    return '${words.date(wall)} ${words.clock(wall.hour * Duration.minutesPerHour + wall.minute)}';
  }

  /// The words the planner has for a class and its dates.
  ClassWords _words(BuildContext context) => ClassWords(
    l10n: context.l10n,
    format: businessClockFormatOf(context),
    services: {change.serviceId: service},
    entries: const {},
  );

  /// Brings the times along; null once they follow, else why they do not.
  Future<String?> _follow(AppLocalizations l10n) async {
    final ClassFollowed done;
    try {
      done = await commands.follow(workspaceId, change, calendar, roomId: _roomId);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('sessions', 'the planned times of a class could not be changed', error: e, stackTrace: st);
      // the changes may be kept already; the next press finds them
      _stands = leftOutcomeUnknown(e);
      return _stands ? l10n.classFollowLost : l10n.classFollowRefused(knownRefusalText(l10n, e) ?? l10n.sessionSaveFailed);
    } finally {
      _readPlannerAgain();
    }
    _done = done;
    _stands = done.stands;
    if (done.lost) return l10n.classFollowLost;
    if (done.refusal case final refusal?) {
      await _readAfterRefusal();
      final reason = planRefusalWords(l10n, refusal);
      return done.stands ? l10n.classFollowStands(reason) : l10n.classFollowRefused(reason);
    }
    return null;
  }

  /// The times once more after a refusal, since somebody may have changed them; what was shown stays where that fails or
  /// nothing is left to press for.
  Future<void> _readAfterRefusal() async {
    final before = left;
    final read = await guardRead<bool>(
      domain: 'sessions',
      message: 'the planned times of a changed class could not be read again',
      read: this.read,
      fallback: (_) => false,
    );
    if (!read || left.following == 0) left = before;
  }

  /// What the planner shows is read again: the timetable, its weeks, the courses and the draft.
  void _readPlannerAgain() => container
    ..invalidate(sessionPlanDraftProvider(workspaceId))
    ..invalidate(sessionTimetableProvider(workspaceId))
    ..invalidate(sessionPlanWeekProvider)
    ..invalidate(sessionCoursesProvider);

  /// The way from a refusal whose changes wait to the calendar where they are published or taken out.
  FormRemedy _wayToPlanner(WidgetRef ref, AppLocalizations l10n) => (
    label: l10n.sessionTimetableOpenCalendar,
    key: const ValueKey('class-follow-planner'),
    run: () async {
      final router = GoRouter.of(ref.context);
      Navigator.of(ref.context).pop(false);
      router.go(Routes.calendarSessions);
      return null;
    },
  );

  /// Says how many times followed and, by day, which could not: the room is taken then. Also when nobody was told.
  Future<void> sayDone(BuildContext context) async {
    AppSnack.success(context, context.l10n.classFollowDone(_done?.followed ?? 0));
    final published = _done?.published;
    if (published == null || (published.notGiven.isEmpty && published.staying.isEmpty && (published.notified || published.moved.isEmpty))) return;
    await showPublished(
      context,
      // who stays was named before the press
      published: PlanPublished(
        applied: published.applied,
        moved: published.moved,
        notGiven: published.notGiven,
        staying: published.staying,
        notified: published.notified,
      ),
      calendar: calendar,
      words: _words(context),
      workspaceId: workspaceId,
    );
  }
}
