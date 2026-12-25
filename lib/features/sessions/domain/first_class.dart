// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A class put on the timetable in one write: the class itself where it is new, who gives it, and one weekly entry for each
// of its days.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'session_leaders.dart';
import 'session_resources.dart' show SessionPractitioner;
import 'session_timetable.dart';

/// The person who fills in the form, in the place of a practitioner's id: the server finds the practitioner they are, or
/// makes them one.
const String callerAsTeacher = 'me';

/// The class still to be made, in the place of a service's id.
const String newClassId = 'new';

/// What a new class starts from; the person changes both.
abstract final class NewClassDefaults {
  static const int durationMinutes = 60;
  static const int places = 12;
}

/// A class to be made with its entries: a service offered as a class.
@immutable
class NewClass {
  const NewClass({required this.name, required this.priceMinor, required this.fields, required this.places});

  final String name;

  /// In minor units of the business's currency.
  final int priceMinor;

  /// What a service carries beside its name and its price, as the service sheet sends it.
  final Map<String, Object?> fields;
  final int places;

  /// The service as the server takes it.
  Map<String, Object?> toPayload() => {...fields, 'name': name, 'price_cents': priceMinor, 'usual_capacity': places};
}

/// A class with its days: [made] is the class to make, null where [entry] names one that exists.
@immutable
class FirstClass {
  const FirstClass({required this.entry, required this.weekdays, this.made});

  final NewClass? made;

  /// What every day has in common; its own weekday is not read.
  final TimetableEntryDraft entry;
  final Set<int> weekdays;

  /// The whole as the server takes it.
  Map<String, Object?> toPayload() => {
    'service': made?.toPayload() ?? {'id': entry.serviceId},
    'entry': entry.toPayload()
      ..remove('service_id')
      ..remove('weekday'),
    'weekdays': weekdays.toList()..sort(),
  };
}

/// What the server made of a first class: the sessions of all its days together, under the first entry.
TimetableSaved firstClassSaved(Map<String, Object?> json) {
  final entries = [
    for (final entry in JsonReader.of(json, context: 'session_first_class_v1').list('entries'))
      TimetableSaved.fromJson((entry as Map).cast<String, Object?>()),
  ];
  return TimetableSaved(
    entryId: entries.first.entryId,
    revision: entries.first.revision,
    made: entries.fold(0, (sum, entry) => sum + entry.made),
    changed: entries.fold(0, (sum, entry) => sum + entry.changed),
    skipped: [for (final entry in entries) ...entry.skipped]..sort(),
  );
}

/// Whether one of the teachers among [leaders] is no practitioner who gives [serviceId] yet.
bool someoneGivesItAnew(List<SessionLeader> leaders, List<SessionPractitioner> practitioners, String serviceId) =>
    leaders.any(
      (leader) =>
          leader.practitionerId == callerAsTeacher ||
          leader.role == LeaderRole.teacher &&
              !practitioners.any((p) => p.id == leader.practitionerId && p.serviceIds.contains(serviceId)),
    );

/// The people a new entry of [serviceId] may be led by. Those who give the class stand first; where nobody does yet,
/// because the class is new or no teacher has it, everybody may and gives it from then on. [me] is the person filling in
/// the form, null where they are a practitioner already.
List<SessionPractitioner> teachersOffered(
  List<SessionPractitioner> practitioners, {
  required String serviceId,
  required String? me,
}) {
  final given = practitioners.any((p) => !p.retired && p.serviceIds.contains(serviceId));
  return [
    for (final p in practitioners)
      if (given || serviceId.isEmpty)
        p
      else
        SessionPractitioner(
          id: p.id,
          displayName: p.displayName,
          memberId: p.memberId,
          hours: p.hours,
          retired: p.retired,
          revision: p.revision,
          serviceIds: {...p.serviceIds, serviceId},
        ),
    if (me != null) SessionPractitioner(id: callerAsTeacher, displayName: me, serviceIds: {serviceId}),
  ];
}

extension FirstClassDay on TimetableEntryDraft {
  /// The entry on [weekday], of the service that was found or made for it; [me] is the practitioner the person filling in the
  /// form is, null where the class does not name them.
  TimetableEntryDraft onDay(int weekday, {required String serviceId, required String? me}) => TimetableEntryDraft(
    serviceId: serviceId,
    practitionerId: practitionerId == callerAsTeacher ? me ?? practitionerId : practitionerId,
    leaders: switch (leaders) {
      null => null,
      final led => [
        for (final leader in led)
          if (leader.practitionerId == callerAsTeacher && me != null) SessionLeader(me, role: leader.role) else leader,
      ],
    },
    roomId: roomId,
    weekday: weekday,
    startMinute: startMinute,
    durationMinutes: durationMinutes,
    capacity: capacity,
    validFrom: validFrom,
    validUntil: validUntil,
    dstPolicy: dstPolicy,
    course: course,
  );
}
