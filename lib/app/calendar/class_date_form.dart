// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One date of a class, changed in words where a hand on the board is not wanted: another day, hour or room, other people
// who lead it, other places, or called off; on this date only or every week from it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/l10n/lexicon.dart';
import '../../core/navigation/routes.dart';
import '../../core/state/keeps_shown_people.dart';
import '../../core/state/settled_value.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/clock.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/form_choice_controls.dart';
import '../../core/ui/form_kit.dart';
import '../../core/ui/open_modal.dart';
import '../../features/money/providers/activity_words_provider.dart';
import '../../features/sessions/domain/class_in_hand.dart';
import '../../features/sessions/domain/class_plan.dart' show samePlan;
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/domain/session_date_statement.dart';
import '../../features/sessions/domain/session_leaders.dart';
import '../../features/sessions/presentation/class_stays_words.dart';
import '../../features/sessions/presentation/session_leaders_field.dart';
import '../../features/sessions/providers/session_providers.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/providers/workspace_providers.dart' show enabledFeaturesSyncProvider;
import 'class_date_draft.dart';
import 'class_moves.dart' show ClassGround;
import 'class_words.dart';

/// Opens the form of the date in [hand], with the rooms and the teachers of [ground]. [save] puts the draft it leaves in
/// place, the class then standing at the given time and place or nowhere; it answers why not, or null. The form leads to
/// who booked the room as a place, where places are booked at all, and with [roster] to the people of the class.
Future<void> openClassDate(
  BuildContext context, {
  required String workspaceId,
  required ClassInHand hand,
  required ClassGround ground,
  required bool roster,
  required Future<String?> Function(List<PlanChange> next, DateStand? at) save,
}) async {
  final l10n = context.l10n, router = GoRouter.of(context), session = hand.session;
  final clock = ProviderScope.containerOf(context, listen: false).read(clockProvider);
  final draft = ClassDateDraft(hand, now: clock.now);
  final words = ClassWords.at(context, hand.facts);
  final room = ground.rooms.where((room) => room.id == session.roomId).firstOrNull;
  void leave(BuildContext form, void Function() go) {
    Navigator.of(form).pop(false);
    go();
  }

  await showScopedFormSheet(context, (ref) {
    final booked = ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.placeBooking);
    final reservations = switch (booked ? room?.place : null) {
      final place? => Uri(
        path: '/reserve',
        queryParameters: {'day': isoDay(hand.at.day), 'resource': place.id},
      ).toString(),
      null => null,
    };
    return AppFormSheet(
      title: l10n.sessionPlannerSessionTitle(session.serviceName, words.date(draft.at.day)),
      submitLabel: l10n.sessionPlannerAddToDraft,
      submitKey: const ValueKey('planner-session-add'),
      onDispose: draft.fields.dispose,
      validate: () => draft.problems(l10n, ground.practitioners),
      onSubmit: () async {
        final next = draft.next;
        return samePlan(next, hand.held) ? null : save(next, draft.off ? null : draft.at);
      },
      builder: (form, refresh) => [
        if (roster || reservations != null)
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              if (roster)
                TextButton.icon(
                  key: const ValueKey('planner-session-roster'),
                  icon: const Icon(Icons.fact_check_outlined),
                  label: Text(l10n.classDateRoster(session.booked, session.capacity)),
                  onPressed: () => leave(form, () => router.push(Routes.sessionRosterOf(session.id))),
                ),
              if (reservations != null)
                TextButton.icon(
                  key: const ValueKey('planner-session-reservations'),
                  icon: const Icon(Icons.event_seat_outlined),
                  label: Text(l10n.directoryReservationsHeading),
                  onPressed: () => leave(form, () => router.go(reservations)),
                ),
            ],
          ),
        _DateFields(
          workspaceId: workspaceId,
          draft: draft,
          words: words,
          rooms: ground.rooms,
          practitioners: ground.practitioners,
          refresh: refresh,
        ),
      ],
    );
  });
}

class _DateFields extends StatelessWidget {
  const _DateFields({
    required this.workspaceId,
    required this.draft,
    required this.words,
    required this.rooms,
    required this.practitioners,
    required this.refresh,
  });

  final String workspaceId;
  final ClassDateDraft draft;
  final ClassWords words;
  final List<SessionRoom> rooms;
  final List<SessionPractitioner> practitioners;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, theme = Theme.of(context), day = words.date(draft.hand.at.day);
    final booked = _booked(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSwitchRow(
          key: const ValueKey('planner-session-cancel'),
          title: l10n.sessionPlannerCancelDate,
          value: draft.off,
          onChanged: (off) => _change(() => draft.off = off),
        ),
        if (!draft.off) ...[
          ..._whenAndWhere(context),
          const FormGap(),
          _DateLeaders(workspaceId: workspaceId, draft: draft, practitioners: practitioners, change: _change),
        ],
        if (draft.lasting != null) ...[
          const FormGap(),
          AppChoiceChips<bool>(
            key: const ValueKey('planner-session-how-far'),
            choices: [
              AppChoice(value: false, label: l10n.classOnce(day), key: const ValueKey('planner-session-once')),
              AppChoice(value: true, label: l10n.classWeekly(day), key: const ValueKey('planner-session-weekly')),
            ],
            selected: draft.weekly,
            onSelected: (weekly) => _change(() => draft.weekly = weekly),
          ),
        ],
        if (booked.isNotEmpty) ...[
          const FormGap(),
          Text(
            booked,
            key: const ValueKey('planner-session-booked'),
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
        ClassStaysLines([
          for (final one in draft.staying) classStaysWords(l10n, words.format, draft.hand.facts.calendar, one),
        ]),
      ],
    );
  }

  /// What becomes of who booked.
  String _booked(BuildContext context) {
    final hand = draft.hand, booked = hand.session.booked, lasts = draft.weekly && draft.lasting != null;
    if (!draft.off) return words.booked(hand, draft.at, weekly: lasts);
    if (lasts) return context.l10n.classBookedStay;
    return booked == 0 ? '' : context.l10n.classCancelBooked(booked);
  }

  void _change(VoidCallback change) {
    change();
    refresh();
  }

  List<Widget> _whenAndWhere(BuildContext context) {
    final l10n = context.l10n, at = draft.at;
    return [
      const FormGap(),
      AppDateField(
        key: const ValueKey('planner-session-day'),
        fieldKey: classDateDay,
        label: l10n.sessionRoomReserveDay,
        value: at.day,
        first: draft.hand.facts.today,
        isRequired: true,
        onChanged: (read) => _change(() {
          draft
            ..day = read
            ..move(day: read.date);
        }),
      ),
      Align(alignment: AlignmentDirectional.centerStart, child: _starts(context)),
      if (at.roomId != null && rooms.isNotEmpty) ...[
        const FormGap(),
        Text(l10n.sessionTimetableRoom, style: Theme.of(context).textTheme.titleSmall),
        AppChoiceChips<String>(
          key: const ValueKey('planner-session-rooms'),
          choices: [
            for (final room in rooms)
              if (!room.retired || room.id == draft.hand.session.roomId)
                AppChoice(value: room.id, label: room.name, key: ValueKey('planner-session-room-${room.id}')),
          ],
          selected: at.roomId,
          onSelected: (id) => _change(() => draft.move(roomId: id)),
        ),
      ],
    ];
  }

  Widget _starts(BuildContext context) => TextButton.icon(
    key: const ValueKey('planner-session-starts'),
    icon: const Icon(Icons.schedule_outlined),
    label: Text(context.l10n.sessionTimetableStarts(words.clock(draft.at.minute))),
    onPressed: () async {
      final minute = draft.at.minute;
      final picked = await showAppTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: minute ~/ Duration.minutesPerHour, minute: minute % Duration.minutesPerHour),
      );
      if (picked != null) _change(() => draft.move(minute: picked.hour * Duration.minutesPerHour + picked.minute));
    },
  );
}

/// Who leads the date and how many places it has, read when the form opens.
class _DateLeaders extends ConsumerWidget {
  const _DateLeaders({
    required this.workspaceId,
    required this.draft,
    required this.practitioners,
    required this.change,
  });

  final String workspaceId;
  final ClassDateDraft draft;
  final List<SessionPractitioner> practitioners;
  final void Function(VoidCallback change) change;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hand = draft.hand;
    final led = switch (hand.session.entryId) {
      final id? => sessionEntryLeadersProvider((
        workspaceId: workspaceId,
        entryId: id,
        on: hand.session.recurrenceDate,
      )),
      null => null,
    };
    final read = led == null
        ? AsyncData(hand.newlyLed(max: ref.watch(sessionMaxLeadersProvider(workspaceId))))
        : ref.watch(led).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    if (read case AsyncData(:final value)) draft.take(value);
    return AsyncReadBody<EntryLeaders?>.part(
      value: read,
      onRetry: () {
        if (led != null) ref.invalidate(led);
      },
      data: (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ..._leaders(context, ref.watch(serviceActivityWordsProvider(workspaceId)).of(hand.session.serviceId)),
          if (draft.knowsOwn) ...[const FormGap(), ..._places(context)],
        ],
      ),
    );
  }

  /// The list of those who lead it, or one teacher where one alone gives a class, in the words of its [activity].
  List<Widget> _leaders(BuildContext context, ActivityWords? activity) {
    final l10n = context.l10n, session = draft.hand.session;
    final teacher = lexiconText(
      context,
      key: 'sessionTimetablePractitioner',
      fallback: l10n.sessionTimetablePractitioner,
      activity: activity,
    );
    return [
      if (draft.severalLead)
        SessionLeadersField(
          key: const ValueKey('planner-session-practitioners'),
          leaders: draft.leaders,
          practitioners: practitioners,
          serviceId: session.serviceId,
          teacherWord: activity == null ? null : teacher,
          max: draft.maxLeaders,
          fieldKey: classDateLeaders,
          keyPrefix: 'planner-session',
          onChanged: (next) => change(() => draft.name(next)),
        )
      else ...[
        Text(teacher, key: const ValueKey('planner-session-practitioner-title'), style: Theme.of(context).textTheme.titleSmall),
        AppChoiceChips<String>(
          key: const ValueKey('planner-session-practitioners'),
          choices: [
            // whoever gives the class, and whoever it stands with now
            for (final teacher in practitioners)
              if (teacher.id == session.practitionerId ||
                  !teacher.retired && teacher.serviceIds.contains(session.serviceId))
                AppChoice(
                  value: teacher.id,
                  label: teacher.displayName,
                  key: ValueKey('planner-session-practitioner-${teacher.id}'),
                ),
          ],
          selected: draft.leaders.leadId,
          onSelected: (id) => change(() => draft.name([SessionLeader(id)])),
        ),
      ],
      if (draft.ownLeaders && !draft.hand.isNew)
        _back(context, 'leaders', l10n.sessionLeadersAsTimetable, classDateLeaders, draft.giveLeadersBack),
    ];
  }

  /// The places of the date beside how many are booked, and what the number written closes. For every week they are
  /// changed on the timetable.
  List<Widget> _places(BuildContext context) {
    final l10n = context.l10n;
    if (draft.weekly && draft.lasting != null) {
      return [Text(l10n.classPlacesWeekly, key: const ValueKey('planner-session-places-weekly'))];
    }
    return [
      AppTextField(
        key: const ValueKey('planner-session-places'),
        controller: draft.fields[classDatePlaces],
        fieldKey: classDatePlaces,
        label: l10n.sessionTimetableCapacity,
        helper: l10n.sessionDatePlacesBooked(draft.bookedPlaces),
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: (_) => change(() {}),
      ),
      if (draft.judged == DatePlaces.full)
        Semantics(
          liveRegion: true,
          child: Text(l10n.sessionDatePlacesFull, key: const ValueKey('planner-session-places-full')),
        ),
      if (draft.ownPlaces && !draft.hand.isNew)
        _back(context, 'places', l10n.sessionDatePlacesAsTimetable, classDatePlaces, draft.givePlacesBack),
    ];
  }

  /// The way back to what the timetable says of [what].
  Widget _back(BuildContext context, String what, String label, String fieldKey, VoidCallback giveBack) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton.icon(
      key: ValueKey('planner-session-$what-back'),
      icon: const Icon(Icons.undo_outlined),
      label: Text(label),
      onPressed: () {
        FormErrorsScope.maybeOf(context)?.onEdit(fieldKey);
        change(giveBack);
      },
    ),
  );
}
