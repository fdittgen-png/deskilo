// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business with one weekly class, for the tests of what a changed class leaves alone: its timetable, its rooms and the
// drafts of its planner, as the Demo keeps them.
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/core/time/workspace_calendar.dart';
import 'package:deskilo/features/sessions/application/class_left_alone_commands.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_change_sets.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_resources.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_timetable.dart';
import 'package:deskilo/features/sessions/data/timetable_session_plan.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

/// The business of the class.
const leftAloneWs = 'ws-1';

/// Wednesday noon; the class is on Thursdays at 18:00, four weeks ahead.
final leftAloneNow = DateTime.utc(2026, 9, 2, 10);

/// The four dates of the class still to come.
final leftAloneThursdays = [for (var i = 0; i < 4; i++) DateTime(2026, 9, 3 + 7 * i)];

/// A business with one weekly class of 12 places in the studio, its first two dates booked by 3 and by 11 people.
class ClassStudio {
  /// [moreHalls]: with a second room of the kind the class may change to.
  ClassStudio({this.moreHalls = false}) {
    timetable = InMemorySessionTimetable(
      today: () => DateTime(2026, 9, 2),
      location: () => zone,
      productWeeksAhead: 4,
      entries: {
        leftAloneWs: [
          TimetableEntry(
            id: 'e-1',
            serviceId: 'yoga',
            practitionerId: 't-1',
            weekday: DateTime.thursday,
            startMinute: 18 * 60,
            durationMinutes: 60,
            capacity: 12,
            validFrom: DateTime(2026, 8, 6),
            roomId: 'studio',
          ),
        ],
      },
    )..placesBooked = (_, date) => taken[date] ?? 0;
    timetable.booked['e-1'] = {...taken.keys};
    drafts = ClassDrafts(timetable);
    sessions = TimetableSessionPlan(
      timetable: timetable,
      location: () => zone,
      serviceName: (_, _) async => 'Yoga',
      dateChanges: timetable.dateChangesOf,
      bookedDates: (id) => {...?timetable.booked[id]},
      placesTakenOn: timetable.placesTaken,
    );
    commands = ClassLeftAloneCommands(
      sessions: sessions,
      timetable: timetable,
      resources: resources,
      drafts: drafts,
      now: () => leftAloneNow,
    );
  }

  final bool moreHalls;
  final zone = tz.getLocation('Europe/Paris');
  final taken = {leftAloneThursdays[0]: 3, leftAloneThursdays[1]: 11};
  late final InMemorySessionTimetable timetable;
  late final TimetableSessionPlan sessions;
  late final resources = InMemorySessionResources(
    offered: (_, _) async => true,
    rooms: {
      leftAloneWs: [
        const SessionRoom(id: 'studio', name: 'Studio', capacity: 20, kind: 'Studio'),
        const SessionRoom(id: 'hall', name: 'Hall', capacity: 30, kind: 'Hall'),
        if (moreHalls) const SessionRoom(id: 'barn', name: 'Barn', capacity: 50, kind: 'Hall'),
      ],
    },
  );
  late final ClassDrafts drafts;
  late final ClassLeftAloneCommands commands;
  late final calendar = WorkspaceCalendar(
    timezone: 'Europe/Paris',
    openWeekdays: const [1, 2, 3, 4, 5, 6],
    workHours: WorkHours.defaults,
    closures: const [],
  );

  /// Somebody else saves the class ahead of the next publication, which is refused for it.
  void refusesOnce() => drafts.before = () async {
    final entry = (await timetable.entries(leftAloneWs)).single;
    await timetable.saveEntry(leftAloneWs, entry.draft, id: entry.id, expectedRevision: entry.revision);
  };

  /// The places of each Thursday, as the timetable gives them now.
  Future<List<int>> places() async {
    final entry = (await timetable.entries(leftAloneWs)).single, own = timetable.dateChangesOf('e-1');
    return [for (final d in leftAloneThursdays) own[d]?.own?.capacity ?? entry.capacity];
  }
}

/// The planner's drafts; [before] runs once ahead of the next publication, and [losesAnswer] swallows its answer.
class ClassDrafts extends InMemorySessionChangeSets {
  ClassDrafts(super._timetable);

  Future<void> Function()? before;
  bool losesAnswer = false;

  /// Refuses to save over a draft, so that a refused one cannot be taken back.
  bool keepsDrafts = false;
  int publications = 0;

  @override
  Future<SessionChangeSet> save(String workspaceId, List<PlanChange> changes, {String? id, int? revision}) async {
    if (keepsDrafts && id != null) throw const PostgrestException(message: 'out of service', code: '500');
    return super.save(workspaceId, changes, id: id, revision: revision);
  }

  @override
  Future<PlanPublished> publish(String workspaceId, {required String id, required int revision, required String requestId}) async {
    publications++;
    final first = before;
    before = null;
    await first?.call();
    final answer = await super.publish(workspaceId, id: id, revision: revision, requestId: requestId);
    if (!losesAnswer) return answer;
    losesAnswer = false;
    throw const PostgrestException(message: 'gateway timeout', code: '504');
  }
}
