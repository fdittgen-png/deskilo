// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The timetable entry as its sheet holds it while it is open (session_timetable_fields.dart shows it), and the problems it
// names before saving, by field.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/time/work_hours.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/service_item.dart';
import '../../workspace/providers/workspace_providers.dart' show readyWorkspaceContextProvider;
import '../domain/session_leaders.dart';
import '../domain/session_resources.dart' show SessionPractitioner;
import '../domain/session_timetable.dart';
import 'session_leader_refusal_words.dart';
import 'session_timetable_course_fields.dart';

/// #4803 -- when the business's working day starts, in minutes after midnight: where a new entry starts.
int timetableDayStart(WidgetRef ref) =>
    (ref.read(readyWorkspaceContextProvider)?.calendar.workHours ?? WorkHours.defaults).startMinutes;

/// The entry as the timetable's sheet holds it while it is open.
class TimetableSheetDraft {
  /// #4803 -- a new entry starts on [today]'s weekday at [dayStartMinute], when the business's working day starts.
  TimetableSheetDraft.of(TimetableEntry? held, DateTime today, {required int dayStartMinute, required this.course})
    : serviceId = held?.serviceId ?? '',
      leaders = [if (held != null) SessionLeader(held.practitionerId)],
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

  /// Who leads the class, in order; the entry's practitioner alone until [readLeaders].
  List<SessionLeader> leaders;

  /// The most people who may lead one class here; 1 offers one practitioner, as a server that knows no leaders does.
  int maxLeaders = 1;

  /// The business's practitioners, read with the fields; null while unknown.
  List<SessionPractitioner>? practitioners;
  bool _leadersRead = false;

  /// The entry changed; null for a new one.
  String? get heldId => _held?.id;

  /// Whether the sheet names several people: when more than one may lead a class, or more than one does since before.
  bool get severalLead => maxLeaders > 1 || leaders.length > 1;

  /// Who leads the class; '' while nobody is chosen.
  String get practitionerId => leaders.leadId ?? '';
  set practitionerId(String id) => leaders = [if (id.isNotEmpty) SessionLeader(id)];

  /// Takes who leads the held entry, once: what the person changed since stays. Null from a server that knows its
  /// practitioner alone.
  void readLeaders(EntryLeaders? read) {
    if (_leadersRead) return;
    _leadersRead = true;
    if (read == null) return;
    maxLeaders = read.maxLeaders;
    if (read.leaders.isNotEmpty) leaders = read.leaders;
  }

  /// What the server would refuse of [leaders], in words; null when it takes them, or while it is not known who gives
  /// the class.
  String? _leadersProblem(AppLocalizations l10n) {
    final known = practitioners;
    if (!severalLead || known == null || serviceId.isEmpty) return null;
    final refusal = sessionLeadersRefusal(leaders, practitioners: known, serviceId: serviceId, max: maxLeaders);
    return refusal == null ? null : sessionLeaderRefusalText(l10n, refusal);
  }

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
        'practitioner': l10n.sessionTimetableChoosePractitioner
      else
        'practitioner': ?_leadersProblem(l10n),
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
    // without the key the server keeps who leads beside the practitioner
    leaders: severalLead ? leaders : null,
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
