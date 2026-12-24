// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of one date of a class in the planner's week: the date called off, or its day, hour, room, leaders and places.
// The leaders and places come with the date once they are read; until then, and from a server that does not know them, the
// form offers the practitioner alone and its change leaves what else the date has as it is.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/state/keeps_shown_people.dart';
import '../../core/state/settled_value.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/form_choice_controls.dart';
import '../../core/ui/form_kit.dart';
import '../../core/ui/open_modal.dart';
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/domain/session_date_statement.dart';
import '../../features/sessions/domain/session_leader_refusal.dart';
import '../../features/sessions/domain/session_leaders.dart';
import '../../features/sessions/domain/session_plan.dart';
import '../../features/sessions/domain/session_timetable.dart' show TimetableLimits;
import '../../features/sessions/presentation/session_leader_refusal_words.dart';
import '../../features/sessions/presentation/session_leaders_field.dart';
import '../../features/sessions/providers/session_providers.dart';
import '../../l10n/app_localizations.dart';
import 'desk_planner_booked.dart' show PlannerBookedFormChoice;

/// What a week's edits read: its days, its rooms and practitioners, its columns, and the wall time of an instant.
typedef PlannerWeek = ({
  List<DateTime> days,
  List<SessionRoom> rooms,
  List<SessionPractitioner> practitioners,
  PlanColumnSource source,
  int Function(DateTime instant) minuteOf,
  DateTime Function(DateTime instant) dateOf,
});

/// The form's fields the form names problems under.
const _placesKey = 'planner-date-places';
const _leadersKey = 'planner-date-leaders';

/// What a date of a class becomes, as the form or a drop leaves it.
class PlannerDateForm {
  PlannerDateForm.of(this.session, this.entry, PlannerWeek week)
    : _now = DateStand(
        day: week.dateOf(session.startsAt),
        minute: week.minuteOf(session.startsAt),
        practitionerId: session.practitionerId,
        roomId: session.roomId,
      ),
      day = week.dateOf(session.startsAt),
      minute = week.minuteOf(session.startsAt),
      roomId = session.roomId,
      leaders = [SessionLeader(session.practitionerId)];

  final PlannedSession session;
  final TimetableEntry entry;

  /// How the date runs now.
  DateStand _now;
  DateTime day;
  int minute;
  String? roomId;

  /// Who shall lead the date; its practitioner alone until [read].
  List<SessionLeader> leaders;
  bool cancel = false;

  /// #3636 -- what becomes of the people booked on the date.
  BookedAnswer booked = BookedAnswer.keep;

  /// The text of the places.
  final FormControllers fields = FormControllers();

  EntryLeaders? _entryLeaders;
  DateLeaders? _date;
  bool _read = false;

  /// Whether the leaders were given back to the timetable; naming somebody makes them the date's own again.
  bool _leadersBack = false;
  bool _placesBack = false;

  /// The day the date runs on now.
  DateTime get sessionDay => _now.day;

  /// Whether the date's leaders and places are known, so the form may change them.
  bool get knowsOwn => _date != null;

  /// The most people who may lead one class.
  int get maxLeaders => _entryLeaders?.maxLeaders ?? 1;

  /// Whether the form names several people: when more than one may lead a class, or more than one does since before.
  bool get severalLead => knowsOwn && (maxLeaders > 1 || leaders.length > 1);

  /// How many places of the date are booked.
  int get bookedPlaces => _date?.booked ?? session.booked;

  /// Takes the date's leaders and places, once: what the person changed since stays. Null from a server that does not
  /// know them.
  void read(EntryLeaders? read) {
    if (_read) return;
    _read = true;
    final date = read?.date;
    if (read == null || date == null || date.leaders.isEmpty) return;
    _entryLeaders = read;
    _date = date;
    leaders = date.leaders;
    _now = DateStand(day: _now.day, minute: _now.minute, practitionerId: date.leaders.first.practitionerId, roomId: _now.roomId);
    fields[_placesKey].text = '${date.capacity}';
  }

  /// [id] leads the date alone: a tap on one practitioner, or a drop in their column.
  void leadBy(String id) => name([SessionLeader(id)]);

  /// [next] lead the date.
  void name(List<SessionLeader> next) {
    _leadersBack = false;
    leaders = next;
  }

  /// The date is led by who the timetable names.
  void giveLeadersBack() {
    leaders = _entryLeaders?.leaders ?? leaders;
    _leadersBack = true;
  }

  /// The date has the places the timetable names.
  void givePlacesBack() {
    fields[_placesKey].text = '${_entryLeaders?.capacity ?? entry.capacity}';
    _placesBack = true;
  }

  /// The number of places written; null while it is none.
  int? get places => int.tryParse(fields.text(_placesKey));

  /// Whether the date has leaders of its own: said so when it was read, or others than the timetable's.
  bool get ownLeaders => switch ((_entryLeaders, _date)) {
    (final entry?, final date?) =>
      !sameLeaders(leaders, entry.leaders) || (date.ownLeaders && !_leadersBack && sameLeaders(leaders, date.leaders)),
    _ => false,
  };

  /// Whether the date has places of its own.
  bool get ownPlaces => switch ((_entryLeaders, _date, places)) {
    (final entry?, final date?, final places?) =>
      places != entry.capacity || (date.ownCapacity && !_placesBack && places == date.capacity),
    _ => false,
  };

  /// What the places written mean for the date; null while they are not known.
  DatePlaces? get judged => switch (_date) {
    final date? => DatePlaces.judge(places, booked: date.booked, most: TimetableLimits.maxCapacity),
    null => null,
  };

  /// The change, or null when nothing changed.
  DateStatement? statement() {
    if (cancel) return const DateStatement(DateCancelled());
    final date = _date;
    return dateStatement(
      entry: entry,
      recurrenceDate: session.recurrenceDate!,
      now: _now,
      asked: DateStand(day: day, minute: minute, practitionerId: leaders.leadId ?? '', roomId: roomId),
      own: date == null
          ? null
          : (
              now: DateOwn(
                leaders: date.ownLeaders ? date.leaders : null,
                capacity: date.ownCapacity ? date.capacity : null,
              ),
              asked: DateOwn(leaders: ownLeaders ? leaders : null, capacity: ownPlaces ? places : null),
            ),
      movedNow: date?.kind == 'moved',
    );
  }

  /// Whether the change concerns the people booked on the date, who are then asked about.
  bool get touchesPeople {
    if (session.booked == 0) return false;
    final statement = this.statement();
    return statement != null &&
        dateTouchesPeople(statement.change, entry: entry, recurrenceDate: session.recurrenceDate!, now: _now);
  }

  /// What the form names before the change is planned, by field.
  FieldErrors problems(AppLocalizations l10n, List<SessionPractitioner> practitioners) {
    final date = _date;
    if (cancel || date == null) return const {};
    return {
      _leadersKey: ?_leadersProblem(l10n, date, practitioners),
      if (places != date.capacity) _placesKey: ?_placesProblem(l10n, date),
    };
  }

  /// What the server would refuse of leaders changed here, in words.
  String? _leadersProblem(AppLocalizations l10n, DateLeaders date, List<SessionPractitioner> practitioners) {
    if (leaders.isEmpty) return l10n.sessionTimetableChoosePractitioner;
    if (sameLeaders(leaders, date.leaders)) return null;
    final refusal = sessionLeadersRefusal(
      leaders,
      practitioners: practitioners,
      serviceId: entry.serviceId,
      max: maxLeaders,
    );
    return refusal == null ? null : sessionLeaderRefusalText(l10n, refusal);
  }

  /// Why the places written cannot be the date's, in words.
  String? _placesProblem(AppLocalizations l10n, DateLeaders date) => switch (judged) {
    DatePlaces.outOfRange => l10n.sessionTimetableCapacityRange('${TimetableLimits.maxCapacity}'),
    DatePlaces.belowBooked => sessionLeaderRefusalText(
      l10n,
      SessionLeaderRefusal(SessionLeaderRefusalReason.placesBooked, date.booked),
    ),
    DatePlaces.full || DatePlaces.open || null => null,
  };

  /// [statement] as a change of the draft, with the answer for the people booked where they are asked about.
  DatePlanned planned(DateStatement statement) => DatePlanned(
    entryId: entry.id,
    expectedRevision: entry.revision,
    recurrenceDate: session.recurrenceDate!,
    change: statement.change,
    booked: !touchesPeople || (statement.change is DateCancelled && booked == BookedAnswer.move)
        ? BookedAnswer.keep
        : booked,
  );
}

/// The date form's fields: cancel the date, or its day, hour, room, leaders and places.
class PlannerDateFields extends ConsumerWidget {
  const PlannerDateFields({
    required this.workspaceId,
    required this.form,
    required this.week,
    required this.refresh,
    super.key,
  });

  final String workspaceId;
  final PlannerDateForm form;
  final PlannerWeek week;
  final VoidCallback refresh;

  PlannedSession get session => form.session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final own = sessionEntryLeadersProvider(
      (workspaceId: workspaceId, entryId: form.entry.id, on: session.recurrenceDate),
    );
    final read = ref.watch(own).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    if (read case AsyncData(:final value)) form.read(value);
    final l10n = context.l10n;
    final title = Theme.of(context).textTheme.titleSmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSwitchRow(
          key: const ValueKey('planner-session-cancel'),
          title: l10n.sessionPlannerCancelDate,
          value: form.cancel,
          onChanged: (v) {
            form.cancel = v;
            refresh();
          },
        ),
        if (!form.cancel) ...[
          const FormGap(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: Text(businessClockFormatOf(context).dates(DateShape.weekdayDate).format(form.day)),
            subtitle: form.knowsOwn ? null : Text(l10n.sessionTimetablePlaces(session.capacity)),
          ),
          Text(l10n.sessionTimetableWeekday, style: title),
          _days(context),
          const FormGap(),
          _starts(context),
          if (session.roomId != null && week.rooms.isNotEmpty) ...[
            const FormGap(),
            Text(l10n.sessionRoomsTitle, style: title),
            _rooms(),
          ],
          const FormGap(),
          AsyncReadBody<EntryLeaders?>.part(
            value: read,
            onRetry: () => ref.invalidate(own),
            data: (_) => _DateOwnFields(this),
          ),
        ],
        // last, so the question appears below the change that raises it
        if (form.touchesPeople) ...[
          const FormGap(),
          PlannerBookedFormChoice(
            answer: form.booked,
            removes: form.cancel,
            onChanged: (a) {
              form.booked = a;
              refresh();
            },
          ),
        ],
      ],
    );
  }

  Widget _days(BuildContext context) {
    final format = businessClockFormatOf(context);
    return AppChoiceChips<DateTime>(
      key: const ValueKey('planner-session-days'),
      choices: [
        for (final d in week.days)
          AppChoice(
            value: d,
            label: format.dates(DateShape.weekdayMonthDay).format(d),
            key: ValueKey('planner-session-day-${d.day}'),
          ),
      ],
      selected: form.day,
      onSelected: (d) {
        form.day = d;
        refresh();
      },
    );
  }

  Widget _starts(BuildContext context) {
    final at = TimeOfDay(hour: form.minute ~/ Duration.minutesPerHour, minute: form.minute % Duration.minutesPerHour);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        key: const ValueKey('planner-session-starts'),
        icon: const Icon(Icons.schedule_outlined),
        label: Text(
          context.l10n.sessionTimetableStarts(
            businessClockFormatOf(context).wallTime(DateTime(2000, 1, 1, at.hour, at.minute)),
          ),
        ),
        onPressed: () async {
          final picked = await showAppTimePicker(context: context, initialTime: at);
          if (picked == null) return;
          form.minute = picked.hour * Duration.minutesPerHour + picked.minute;
          refresh();
        },
      ),
    );
  }

  Widget _rooms() => AppChoiceChips<String>(
    key: const ValueKey('planner-session-rooms'),
    choices: [
      for (final r in week.rooms)
        if (!r.retired || r.id == session.roomId)
          AppChoice(value: r.id, label: r.name, key: ValueKey('planner-session-room-${r.id}')),
    ],
    selected: form.roomId,
    onSelected: (id) {
      form.roomId = id;
      refresh();
    },
  );
}

/// Who leads the date and its places, read with it.
class _DateOwnFields extends StatelessWidget {
  const _DateOwnFields(this.f);

  final PlannerDateFields f;

  PlannerDateForm get _form => f.form;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ..._leaders(context),
      if (_form.knowsOwn) ...[const FormGap(), ..._places(context)],
    ],
  );

  /// The people who lead the date: the list, or one practitioner where one alone leads a class.
  List<Widget> _leaders(BuildContext context) {
    final l10n = context.l10n;
    void name(List<SessionLeader> next) {
      _form.name(next);
      f.refresh();
    }

    return [
      if (_form.severalLead)
        SessionLeadersField(
          key: const ValueKey('planner-session-practitioners'),
          leaders: _form.leaders,
          practitioners: f.week.practitioners,
          serviceId: _form.entry.serviceId,
          max: _form.maxLeaders,
          fieldKey: _leadersKey,
          keyPrefix: 'planner-session',
          onChanged: name,
        )
      else ...[
        Text(l10n.sessionPractitionersTitle, style: Theme.of(context).textTheme.titleSmall),
        AppChoiceChips<String>(
          key: const ValueKey('planner-session-practitioners'),
          choices: [
            for (final p in f.week.practitioners)
              if (!p.retired || p.id == f.session.practitionerId)
                AppChoice(value: p.id, label: p.displayName, key: ValueKey('planner-session-practitioner-${p.id}')),
          ],
          selected: _form.leaders.leadId,
          onSelected: (id) {
            FormErrorsScope.maybeOf(context)?.onEdit(_leadersKey);
            name([SessionLeader(id)]);
          },
        ),
        const FieldProblem(key: ValueKey('planner-session-practitioner-error'), fieldKey: _leadersKey),
      ],
      if (_form.ownLeaders)
        _back(
          key: const ValueKey('planner-session-leaders-back'),
          label: l10n.sessionLeadersAsTimetable,
          onPressed: () {
            FormErrorsScope.maybeOf(context)?.onEdit(_leadersKey);
            _form.giveLeadersBack();
            f.refresh();
          },
        ),
    ];
  }

  /// The date's places, beside how many are booked, and what the number written closes.
  List<Widget> _places(BuildContext context) {
    final l10n = context.l10n;
    return [
      AppTextField(
        key: const ValueKey('planner-session-places'),
        controller: _form.fields[_placesKey],
        fieldKey: _placesKey,
        label: l10n.sessionTimetableCapacity,
        helper: l10n.sessionDatePlacesBooked(_form.bookedPlaces),
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: (_) => f.refresh(),
      ),
      if (_form.judged == DatePlaces.full)
        Semantics(
          liveRegion: true,
          child: Text(l10n.sessionDatePlacesFull, key: const ValueKey('planner-session-places-full')),
        ),
      if (_form.ownPlaces)
        _back(
          key: const ValueKey('planner-session-places-back'),
          label: l10n.sessionDatePlacesAsTimetable,
          onPressed: () {
            FormErrorsScope.maybeOf(context)?.onEdit(_placesKey);
            _form.givePlacesBack();
            f.refresh();
          },
        ),
    ];
  }

  /// The way back to what the timetable says.
  Widget _back({required Key key, required String label, required VoidCallback onPressed}) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton.icon(key: key, icon: const Icon(Icons.undo_outlined), label: Text(label), onPressed: onPressed),
  );
}
