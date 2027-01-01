// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 (studio S2) -- the fields of a timetable entry's sheet (session_timetable_editor.dart): the class, who gives it
// and in which room, the day and time, the duration and places, the first and last day, and what a clock change does.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/lexicon.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/text/collation.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/field_pair.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/service_item.dart';
import '../../money/providers/activity_words_provider.dart';
import '../../money/providers/money_providers.dart' show allServicesProvider;
import '../../profile/providers/profile_providers.dart' show myProfileProvider;
import '../../workspace/providers/workspace_providers.dart' show myMemberProvider;
import '../domain/first_class.dart';
import '../domain/session_leaders.dart';
import '../domain/session_timetable.dart';
import '../providers/session_providers.dart';
import 'class_rows.dart' show noRoomRow;
import 'session_leaders_field.dart';
import 'session_teacher_name_ask.dart';
import 'session_timetable_course_fields.dart';
import 'session_timetable_day_field.dart';
import 'session_timetable_new_class.dart';
import 'session_timetable_sheet_draft.dart';

export 'session_timetable_sheet_draft.dart';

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
  /// the class chosen before proposed takes the new class's value; one the person typed is kept. A teacher who does
  /// not give the new class is unchosen; the organisers stay.
  void _pick(ServiceItem s, List<ServiceItem> services, List<SessionPractitioner> practitioners) {
    final before = services.where((x) => x.id == f.draft.serviceId).firstOrNull;
    final wasNew = f.draft.makesClass;
    void propose(String key, int? previous, int? next) {
      final text = f.fields.text(key);
      if (next != null && (text.isEmpty || text == '$previous')) f.fields[key].text = '$next';
    }

    propose('entryDuration', wasNew ? NewClassDefaults.durationMinutes : before?.durationMinutes, s.durationMinutes);
    propose('entryCapacity', wasNew ? f.draft.placesProposed : before?.session.usualCapacity, s.session.usualCapacity);
    f.draft
      ..serviceId = s.id
      ..roomNeeded = s.session.delivery != ServiceDelivery.online;
    f.draft.leaders = f.draft.leaders.forService(s.id, practitioners);
  }

  /// Once for a new entry: where the business has one class, one teacher or one room it is chosen, and where it has none,
  /// the new class, the person themselves and "No room yet" are. After the frame, since it writes into the fields.
  void _preselect(
    BuildContext context,
    List<ServiceItem> services,
    List<SessionPractitioner> practitioners,
    List<SessionRoom> rooms,
  ) {
    final makes = f.draft.newClass != null;
    if (f.draft.heldId != null || f.draft.preselected || !makes && services.isEmpty) return;
    f.draft.preselected = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      final teachers = practitioners.where((p) => !p.retired).toList();
      final places = rooms.where((r) => !r.retired).toList();
      if (services.isEmpty) {
        f.draft.chooseNewClass(f.fields);
      } else if (services.length == 1) {
        _pick(services.single, services, teachers);
      }
      if (f.draft.leaders.isEmpty && (teachers.length == 1 || makes && teachers.isEmpty)) {
        f.draft.practitionerId = teachers.firstOrNull?.id ?? callerAsTeacher;
      }
      if (f.draft.roomChoice.isEmpty && places.length < 2) f.draft.roomChoice = places.firstOrNull?.id ?? noRoomRow;
      f.draft.proposePlaces(f.fields, rooms);
      f.refresh();
    });
  }

  /// The person filling in the form as a teacher to choose, where no practitioner is linked to them; without their name
  /// while none may be shown. The server finds one they wrote down under their own name.
  String? _me(BuildContext context, WidgetRef ref, List<SessionPractitioner> practitioners) {
    final member = ref.watch(myMemberProvider).value;
    final name = ref.watch(myProfileProvider).value?.displayName.trim() ?? '';
    if (practitioners.any((p) => !p.retired && p.memberId != null && p.memberId == member?.id)) return null;
    final l10n = context.l10n;
    return name.isEmpty || !ref.watch(keepsShownPeopleProvider) ? l10n.sessionTeacherYouAlone : l10n.sessionTeacherYou(name);
  }

  /// A held entry's leaders are read first: the sheet never offers, or saves, less than the entry has.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final heldId = f.draft.heldId;
    if (heldId == null) {
      f.draft.maxLeaders = ref.watch(sessionMaxLeadersProvider(f.workspaceId));
      return _reads(context, ref);
    }
    final leaders = sessionEntryLeadersProvider((workspaceId: f.workspaceId, entryId: heldId, on: null));
    return AsyncReadBody<EntryLeaders?>.part(
      value: ref.watch(leaders).shownRead(keep: ref.watch(keepsShownPeopleProvider)),
      onRetry: () => ref.invalidate(leaders),
      data: (read) {
        f.draft.readLeaders(read);
        return _reads(context, ref);
      },
    );
  }

  /// The services, the practitioners and the rooms to choose from.
  Widget _reads(BuildContext context, WidgetRef ref) =>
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
                _choices(context, ref, serviceList, practitionerList, roomList),
          ),
        ),
      );

  /// The classes to choose from, and "New class" where the form can make one, under the word of the [activity] of the
  /// one chosen.
  Widget _service(BuildContext context, List<ServiceItem> services, List<SessionPractitioner> asRead, List<SessionRoom> rooms, ActivityWords? activity) {
    final l10n = context.l10n, draft = f.draft;
    return _ChipGroup(
      key: const ValueKey('session-timetable-service-group'),
      title: lexiconText(context, key: 'sessionTimetableService', fallback: l10n.sessionTimetableService, activity: activity),
      fieldKey: 'service',
      choices: {
        for (final s in services) s.id: s.name,
        if (draft.heldId == null && draft.newClass != null) newClassId: l10n.sessionClassNew,
      },
      selected: draft.serviceId,
      onSelected: (id) => id == newClassId
          ? (f.draft..chooseNewClass(f.fields)).proposePlaces(f.fields, rooms)
          : _pick(
              services.firstWhere((s) => s.id == id),
              services,
              draft.heldId != null || draft.newClass == null
                  ? asRead
                  : teachersOffered(asRead, serviceId: id, me: ''),
            ),
      refresh: f.refresh,
    );
  }

  /// The rooms in use and "No room yet".
  Widget _room(AppLocalizations l10n, List<SessionRoom> rooms) {
    final draft = f.draft;
    return _ChipGroup(
      key: const ValueKey('session-timetable-room-group'),
      title: l10n.sessionTimetableRoom,
      fieldKey: 'room',
      choices: {
        for (final r in rooms)
          if (!r.retired || r.id == draft.roomId) r.id: r.name,
        noRoomRow: l10n.sessionNoRoomYet,
      },
      selected: draft.roomChoice,
      onSelected: (id) => (draft..roomChoice = id).proposePlaces(f.fields, rooms),
      refresh: f.refresh,
    );
  }

  Widget _choices(
    BuildContext context,
    WidgetRef ref,
    List<ServiceItem> all,
    List<SessionPractitioner> asRead,
    List<SessionRoom> rooms,
  ) {
    final l10n = context.l10n;
    final draft = f.draft;
    final services = _classes(all, draft.serviceId);
    _preselect(context, services, asRead, rooms);
    draft.asRead = asRead;
    if (services.isEmpty && draft.newClass == null) {
      return Text(l10n.sessionTimetableNoClasses, key: const ValueKey('session-timetable-no-classes'));
    }
    final practitioners = draft.heldId != null || draft.newClass == null
        ? asRead
        : teachersOffered(asRead, serviceId: draft.serviceId, me: _me(context, ref, asRead));
    // #4804 -- the room's capacity, which the places may not pass
    draft.roomCapacity = rooms.where((r) => r.id == draft.roomId).firstOrNull?.capacity;
    draft.practitioners = practitioners;
    draft.readService(services.where((s) => s.id == draft.serviceId).firstOrNull);
    // #4804 -- only the practitioners who give the class chosen (and the one the entry holds)
    final giving = [
      for (final p in practitioners)
        if ((!p.retired && (draft.serviceId.isEmpty || p.serviceIds.contains(draft.serviceId))) || p.id == draft.practitionerId) p,
    ];
    final chosen = giving.where((p) => p.id == draft.practitionerId).firstOrNull;
    final activity = ref.watch(serviceActivityWordsProvider(f.workspaceId)).of(draft.serviceId);
    // nobody without hours of their own is outside them
    final outside = chosen != null && chosen.hours.isNotEmpty &&
        !weeklyHoursHold(chosen.hours, weekday: draft.weekday, startMinute: draft.startMinute,
            durationMinutes: int.tryParse(f.fields.text('entryDuration')) ?? 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _service(context, services, asRead, rooms, activity),
        if (draft.makesClass) ...[
          const FormGap(),
          NewClassFields(key: const ValueKey('session-timetable-new-class'), draft: draft.newClass!, fields: f.fields),
        ],
        if (draft.course.given) TimetableCourseFields(draft: draft.course, fields: f.fields),
        const FormGap(),
        if (draft.severalLead)
          SessionLeadersField(
            key: const ValueKey('session-timetable-practitioner-group'),
            leaders: draft.leaders,
            practitioners: practitioners,
            serviceId: draft.serviceId,
            teacherWord: activity == null
                ? null
                : lexiconText(context, key: 'sessionTimetablePractitioner', fallback: l10n.sessionTimetablePractitioner, activity: activity),
            max: draft.maxLeaders,
            fieldKey: 'practitioner',
            keyPrefix: 'session-timetable',
            onChanged: (next) {
              draft.leaders = next;
              f.refresh();
            },
          )
        else
          _ChipGroup(
            key: const ValueKey('session-timetable-practitioner-group'),
            title: lexiconText(context, key: 'sessionTimetablePractitioner', fallback: l10n.sessionTimetablePractitioner, activity: activity),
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
        if (draft.roomNeeded) ...[const FormGap(), _room(l10n, rooms)],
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
        TimetableDayField(draft: draft, days: days, refresh: refresh),
        const FormGap(),
        _StartTimeField(draft: draft, refresh: refresh),
        const FormGap(),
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
            onChanged: (text) => draft.placesTyped = text.isNotEmpty,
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
        _MoreFields(draft: draft, refresh: refresh),
      ],
    );
  }
}

/// The time the class starts at, as a field with its label; a tap opens the clock.
class _StartTimeField extends StatelessWidget {
  const _StartTimeField({required this.draft, required this.refresh});

  final TimetableSheetDraft draft;
  final VoidCallback refresh;

  /// Asks for the time and takes what was picked.
  Future<void> _pick(BuildContext context, TimeOfDay now) async {
    final picked = await showAppTimePicker(context: context, initialTime: now);
    if (picked == null) return;
    draft.startMinute = picked.hour * 60 + picked.minute;
    refresh();
  }

  @override
  Widget build(BuildContext context) {
    final now = TimeOfDay(hour: draft.startMinute ~/ 60, minute: draft.startMinute % 60);
    return Semantics(
      button: true,
      child: InkWell(
        key: const ValueKey('session-timetable-starts'),
        onTap: () => _pick(context, now),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: context.l10n.sessionTimetableStartTime,
            suffixIcon: const Icon(Icons.schedule_outlined),
          ),
          child: Text(appFormatOf(context).timeOfDay(draft.startMinute)),
        ),
      ),
    );
  }
}

/// What is rarely needed, closed until it is asked for: what the class does on a day the clock changes. Open from the start
/// where an entry holds another answer than the usual one, so that it is seen.
class _MoreFields extends StatelessWidget {
  const _MoreFields({required this.draft, required this.refresh});

  final TimetableSheetDraft draft;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ExpansionTile(
      key: const ValueKey('session-timetable-more'),
      title: Text(l10n.featureMore),
      tilePadding: EdgeInsets.zero,
      initiallyExpanded: draft.dstPolicy != DstPolicy.earlier,
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.sessionTimetableClockChange, style: Theme.of(context).textTheme.titleSmall),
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
