// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 (studio S2) -- the fields of a timetable entry's sheet (session_timetable_editor.dart) and the entry as the sheet
// holds it while it is open: the class, who gives it and in which room, the day and time, the duration and places, the
// first and last day, and what a clock change does; the problems it names before saving, by field.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/lexicon.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/text/collation.dart';
import '../../../core/time/work_hours.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/field_pair.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/service_item.dart';
import '../../money/providers/money_providers.dart' show allServicesProvider;
import '../../workspace/providers/workspace_providers.dart' show readyWorkspaceContextProvider;
import '../domain/session_timetable.dart';
import '../providers/session_providers.dart';
import 'session_teacher_name_ask.dart';
import 'session_timetable_course_fields.dart';

/// The fields of an entry's sheet: the class or the course, who gives it and where, the day and time, the duration and places, the first
/// and last day, and what a clock change does.
class TimetableEntryFields extends StatelessWidget {
  const TimetableEntryFields({
    super.key,
    required this.workspaceId,
    required this.draft,
    required this.fields,
    required this.days,
    required this.refresh,
  });

  final String workspaceId;
  final TimetableSheetDraft draft;
  final FormControllers fields;
  final List<({int weekday, String name})> days;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [_WhoAndWhere(this), _WhenAndHow(this)],
  );
}

/// The class, who gives it and in which room.
class _WhoAndWhere extends ConsumerWidget {
  const _WhoAndWhere(this.f);

  final TimetableEntryFields f;

  /// The services the entry may be of: those offered as a class or a course, and the one it holds.
  static List<ServiceItem> _classes(List<ServiceItem> all, String held) => [
    for (final s in all)
      if ((s.active && (s.session.offeredAs == ServiceOffer.klass || s.session.offeredAs == ServiceOffer.course)) ||
          s.id == held)
        s,
  ]..sort((a, b) => compareNames(a.name, b.name));

  /// A class chosen: the room it needs, and its duration and places. #4804 -- a field still empty or still showing what
  /// the class chosen before proposed takes the new class's value; one the person typed is kept. A practitioner who
  /// does not give the new class is unchosen.
  void _pick(ServiceItem s, List<ServiceItem> services, List<SessionPractitioner> practitioners) {
    final before = services.where((x) => x.id == f.draft.serviceId).firstOrNull;
    void propose(String key, int? previous, int? next) {
      final text = f.fields.text(key);
      if (next != null && (text.isEmpty || text == '$previous')) f.fields[key].text = '$next';
    }

    propose('entryDuration', before?.durationMinutes, s.durationMinutes);
    propose('entryCapacity', before?.session.usualCapacity, s.session.usualCapacity);
    f.draft
      ..serviceId = s.id
      ..roomNeeded = s.session.delivery != ServiceDelivery.online;
    final held = practitioners.where((p) => p.id == f.draft.practitionerId).firstOrNull;
    if (held != null && !held.serviceIds.contains(s.id)) f.draft.practitionerId = '';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      AsyncReadBody<List<ServiceItem>>.part(
        value: ref.watch(allServicesProvider),
        onRetry: () => ref.invalidate(allServicesProvider),
        data: (serviceList) => AsyncReadBody<List<SessionPractitioner>>.part(
          value: ref.watch(sessionPractitionersProvider(f.workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider)),
          onRetry: () =>
              ref.invalidate(sessionPractitionersProvider(f.workspaceId)),
          data: (practitionerList) => AsyncReadBody<List<SessionRoom>>.part(
            value: ref.watch(sessionRoomsProvider(f.workspaceId)),
            onRetry: () => ref.invalidate(sessionRoomsProvider(f.workspaceId)),
            data: (roomList) =>
                _choices(context, serviceList, practitionerList, roomList),
          ),
        ),
      );

  Widget _choices(
    BuildContext context,
    List<ServiceItem> all,
    List<SessionPractitioner> practitioners,
    List<SessionRoom> rooms,
  ) {
    final l10n = context.l10n;
    final draft = f.draft;
    final services = _classes(all, draft.serviceId);
    // #4804 -- the room's capacity, which the places may not pass
    draft.roomCapacity = rooms.where((r) => r.id == draft.roomId).firstOrNull?.capacity;
    draft.readService(services.where((s) => s.id == draft.serviceId).firstOrNull);
    // #4804 -- only the practitioners who give the class chosen (and the one the entry holds)
    final giving = [
      for (final p in practitioners)
        if ((!p.retired && (draft.serviceId.isEmpty || p.serviceIds.contains(draft.serviceId))) || p.id == draft.practitionerId) p,
    ];
    final chosen = giving.where((p) => p.id == draft.practitionerId).firstOrNull;
    final outside = chosen != null &&
        !weeklyHoursHold(chosen.hours, weekday: draft.weekday, startMinute: draft.startMinute,
            durationMinutes: int.tryParse(f.fields.text('entryDuration')) ?? 0);
    if (services.isEmpty) {
      return Text(
        l10n.sessionTimetableNoClasses,
        key: const ValueKey('session-timetable-no-classes'),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ChipGroup(
          key: const ValueKey('session-timetable-service-group'),
          title: lexiconText(context, key: 'sessionTimetableService', fallback: l10n.sessionTimetableService),
          fieldKey: 'service',
          choices: {for (final s in services) s.id: s.name},
          selected: draft.serviceId,
          onSelected: (id) => _pick(services.firstWhere((s) => s.id == id), services, practitioners),
          refresh: f.refresh,
        ),
        if (draft.course.given) TimetableCourseFields(draft: draft.course, fields: f.fields),
        const FormGap(),
        _ChipGroup(
          key: const ValueKey('session-timetable-practitioner-group'),
          title: lexiconText(context, key: 'sessionTimetablePractitioner', fallback: l10n.sessionTimetablePractitioner),
          fieldKey: 'practitioner',
          choices: {for (final p in giving) p.id: p.displayName},
          selected: draft.practitionerId,
          onSelected: (id) => draft.practitionerId = id,
          refresh: f.refresh,
        ),
        if (giving.isEmpty)
          Text(l10n.sessionTimetableNoPractitionerGives, key: const ValueKey('session-timetable-no-practitioner'))
        else if (outside)
          Text(l10n.sessionTimetableOutsideHours(chosen.displayName), key: const ValueKey('session-timetable-outside-hours')),
        SessionTeacherNameAsk(workspaceId: f.workspaceId, practitioner: chosen),
        if (draft.roomNeeded) ...[
          const FormGap(),
          _ChipGroup(
            key: const ValueKey('session-timetable-room-group'),
            title: l10n.sessionTimetableRoom,
            fieldKey: 'room',
            choices: {
              for (final r in rooms)
                if (!r.retired || r.id == draft.roomId) r.id: r.name,
            },
            selected: draft.roomId ?? '',
            onSelected: (id) => draft.roomId = id,
            refresh: f.refresh,
          ),
        ],
      ],
    );
  }
}

/// One choice of the sheet as chips under its title, with the error the form names for it below them.
class _ChipGroup extends StatelessWidget {
  const _ChipGroup({
    super.key,
    required this.title,
    required this.fieldKey,
    required this.choices,
    required this.selected,
    required this.onSelected,
    required this.refresh,
  });

  final String title;
  final String fieldKey;

  /// id -> label, in order.
  final Map<String, String> choices;

  /// '' = none chosen.
  final String selected;
  final ValueChanged<String> onSelected;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleSmall),
      AppChoiceChips<String>(
        key: ValueKey('session-timetable-$fieldKey-chips'),
        choices: [
          for (final e in choices.entries)
            AppChoice(
              value: e.key,
              label: e.value,
              key: ValueKey('session-timetable-$fieldKey-${e.key}'),
            ),
        ],
        selected: selected.isEmpty ? null : selected,
        onSelected: (id) {
          FormErrorsScope.maybeOf(context)?.onEdit(fieldKey);
          onSelected(id);
          refresh();
        },
      ),
      FieldProblem(key: ValueKey('session-timetable-$fieldKey-error'), fieldKey: fieldKey),
    ],
  );
}

/// The day and time, the duration and places, the first and last day, and what a clock change does.
class _WhenAndHow extends StatelessWidget {
  const _WhenAndHow(this.f);

  final TimetableEntryFields f;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final draft = f.draft;
    final fields = f.fields;
    final days = f.days;
    final refresh = f.refresh;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        Text(
          l10n.sessionTimetableWeekday,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        AppChoiceChips<int>(
          key: const ValueKey('session-timetable-days'),
          choices: [
            for (final d in days)
              AppChoice(
                value: d.weekday,
                label: d.name,
                key: ValueKey('session-timetable-day-${d.weekday}'),
              ),
          ],
          selected: draft.weekday,
          onSelected: (d) {
            draft.weekday = d;
            refresh();
          },
        ),
        const FormGap(),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const ValueKey('session-timetable-starts'),
            icon: const Icon(Icons.schedule_outlined),
            label: Text(
              l10n.sessionTimetableStarts(
                MaterialLocalizations.of(context).formatTimeOfDay(
                  TimeOfDay(
                    hour: draft.startMinute ~/ 60,
                    minute: draft.startMinute % 60,
                  ),
                ),
              ),
            ),
            onPressed: () async {
              final picked = await showAppTimePicker(
                context: context,
                initialTime: TimeOfDay(
                  hour: draft.startMinute ~/ 60,
                  minute: draft.startMinute % 60,
                ),
              );
              if (picked == null) return;
              draft.startMinute = picked.hour * 60 + picked.minute;
              refresh();
            },
          ),
        ),
        FieldPair(
          labels: (l10n.sessionTimetableDuration, l10n.sessionTimetableCapacity),
          first: AppTextField(
            key: const ValueKey('session-timetable-duration'),
            controller: fields['entryDuration'],
            fieldKey: 'entryDuration',
            label: l10n.sessionTimetableDuration,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          second: AppTextField(
            key: const ValueKey('session-timetable-capacity'),
            controller: fields['entryCapacity'],
            fieldKey: 'entryCapacity',
            label: l10n.sessionTimetableCapacity,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
        ),
        const FormGap(),
        FieldPair(
          labels: (l10n.sessionTimetableFrom, l10n.sessionTimetableUntil),
          first: AppDateField(
            key: const ValueKey('session-timetable-from'),
            fieldKey: 'from',
            label: l10n.sessionTimetableFrom,
            value: draft.validFrom,
            isRequired: true,
            onChanged: draft.readFrom,
          ),
          second: AppDateField(
            key: const ValueKey('session-timetable-until'),
            fieldKey: 'until',
            label: l10n.sessionTimetableUntil,
            value: draft.validUntil,
            onChanged: draft.readUntil,
          ),
        ),
        const FormGap(),
        Text(
          l10n.sessionTimetableClockChange,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        AppChoiceChips<DstPolicy>(
          key: const ValueKey('session-timetable-dst'),
          choices: [
            AppChoice(
              value: DstPolicy.earlier,
              label: l10n.sessionTimetableClockBefore,
              key: const ValueKey('session-timetable-dst-earlier'),
            ),
            AppChoice(
              value: DstPolicy.later,
              label: l10n.sessionTimetableClockAfter,
              key: const ValueKey('session-timetable-dst-later'),
            ),
          ],
          selected: draft.dstPolicy,
          onSelected: (p) {
            draft.dstPolicy = p;
            refresh();
          },
        ),
      ],
    );
  }
}

/// #4803 -- when the business's working day starts, in minutes after midnight: where a new entry starts.
int timetableDayStart(WidgetRef ref) =>
    (ref.read(readyWorkspaceContextProvider)?.calendar.workHours ?? WorkHours.defaults).startMinutes;

/// The entry as the timetable's sheet holds it while it is open.
class TimetableSheetDraft {
  /// #4803 -- a new entry starts on [today]'s weekday at [dayStartMinute], when the business's working day starts.
  TimetableSheetDraft.of(TimetableEntry? held, DateTime today, {required int dayStartMinute, required this.course})
    : serviceId = held?.serviceId ?? '',
      practitionerId = held?.practitionerId ?? '',
      roomId = held?.roomId,
      roomNeeded = held == null || held.roomId != null,
      weekday = held?.weekday ?? today.weekday,
      startMinute = held?.startMinute ?? dayStartMinute,
      validFrom = held?.validFrom ?? today,
      validUntil = held?.validUntil,
      dstPolicy = held?.dstPolicy ?? DstPolicy.earlier,
      _held = held;

  final TimetableEntry? _held;

  /// The course part of the sheet.
  final TimetableCourseDraft course;
  String serviceId;
  String practitionerId;
  String? roomId;
  bool roomNeeded;

  /// #4804 -- the chosen room's capacity, read with the rooms; null while unknown.
  int? roomCapacity;
  int weekday;
  int startMinute;
  DateTime validFrom;
  DateTime? validUntil;
  DstPolicy dstPolicy;

  /// #4797 -- what the two dates' texts read as: an unreadable or empty "From" and an unreadable "Until" are problems
  /// under their fields, never a date kept from before or an entry without an end.
  DateInputProblem? fromProblem, untilProblem;
  bool fromMissing = false;

  /// The entry's course, while the entry is still of the service the course belongs to.
  String? get _courseSeriesId => serviceId == _held?.serviceId ? _held?.courseSeriesId : null;

  /// Reads what [service], the one chosen, says of a course: that it is offered as one, and what it costs. An entry that
  /// has a course keeps its fields, however the service is offered since.
  void readService(ServiceItem? service) => course
    ..given = service?.session.offeredAs == ServiceOffer.course || _courseSeriesId != null
    ..servicePriceMinor = service?.priceCents ?? 0;

  void readFrom(DateRead read) {
    fromProblem = read.problem;
    fromMissing = read.date == null && read.problem == null;
    if (read.date case final d?) validFrom = d;
  }

  void readUntil(DateRead read) {
    untilProblem = read.problem;
    validUntil = read.date;
  }

  /// What the form names before saving, by field.
  FieldErrors problems(FormControllers fields, AppLocalizations l10n) {
    final made = build(fields);
    final problems = timetableProblems(made, roomNeeded: roomNeeded, roomCapacity: roomCapacity);
    return {
      if (fromProblem case final p?)
        'from': dateInputProblemText(l10n, p)
      else if (fromMissing)
        'from': l10n.dateFieldRequired,
      if (untilProblem case final p?) 'until': dateInputProblemText(l10n, p),
      if (problems.contains(TimetableProblem.serviceMissing))
        'service': l10n.sessionTimetableChooseService,
      ...course.problems(fields, l10n),
      if (problems.contains(TimetableProblem.practitionerMissing))
        'practitioner': l10n.sessionTimetableChoosePractitioner,
      if (problems.contains(TimetableProblem.roomMissing))
        'room': l10n.sessionTimetableChooseRoom,
      if (untilProblem == null && problems.contains(TimetableProblem.untilBeforeFrom))
        'until': l10n.sessionTimetableUntilBeforeFrom,
      if (problems.contains(TimetableProblem.capacityOutOfRange))
        'entryCapacity': l10n.sessionTimetableCapacityRange(
          '${TimetableLimits.maxCapacity}',
        ),
      if (problems.contains(TimetableProblem.capacityAboveRoom))
        'entryCapacity': l10n.sessionTimetableCapacityAboveRoom(roomCapacity ?? 0),
      if (problems.contains(TimetableProblem.durationOutOfRange))
        'entryDuration': l10n.sessionTimetableDurationRange(
          '${TimetableLimits.minDurationMinutes}',
          '${TimetableLimits.maxDurationMinutes}',
        ),
    };
  }

  TimetableEntryDraft build(FormControllers fields) => TimetableEntryDraft(
    serviceId: serviceId,
    practitionerId: practitionerId,
    roomId: roomNeeded ? roomId : null,
    courseSeriesId: _courseSeriesId,
    course: course.build(fields),
    weekday: weekday,
    startMinute: startMinute,
    durationMinutes: int.tryParse(fields.text('entryDuration')) ?? 0,
    bufferBeforeMinutes: _held?.bufferBeforeMinutes ?? 0,
    bufferAfterMinutes: _held?.bufferAfterMinutes ?? 0,
    capacity: int.tryParse(fields.text('entryCapacity')) ?? 0,
    validFrom: validFrom,
    validUntil: validUntil,
    dstPolicy: dstPolicy,
    retired: _held?.retired ?? false,
  );
}
