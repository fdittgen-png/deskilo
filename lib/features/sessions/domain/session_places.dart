// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where and by whom a service is given, as its activity and the engagements of who gives it say, for sessions kept in memory:
// the server's one rule (session_place_refusal) and when somebody works for a service (session_practitioner_ways).
import 'practitioner_engagements.dart';
import 'session_engagement_choice.dart' show engagementsInForce;
import 'session_resources.dart';

/// The rooms and the teachers an activity names; each empty where it leaves it to the business.
typedef ActivityPlaces = ({Set<String> roomIds, Set<String> practitionerIds});

/// A span of somebody's week for a service, with the engagement they give it under; none where none is in force.
typedef WorkedSpan = ({WeeklyHours span, PractitionerEngagement? under});

/// Answers for the sessions kept in memory where and by whom a service may be given, from what the sheets saved.
class SessionPlaces {
  const SessionPlaces({required this.activityOf, required this.engagementsOf});

  /// What the activity of a service names.
  final ActivityPlaces Function(String workspaceId, String serviceId) activityOf;

  /// The engagements of a practitioner.
  final List<PractitionerEngagement> Function(String workspaceId, String practitionerId) engagementsOf;

  /// When [practitioner] works for [serviceId] on the weekday of [day]: the week of each engagement in force that covers it,
  /// or the practitioner's own where it has none.
  List<WorkedSpan> worked(String workspaceId, SessionPractitioner practitioner, String serviceId, DateTime day) {
    final inForce = engagementsInForce(engagementsOf(workspaceId, practitioner.id), serviceId: serviceId, day: day);
    return [
      for (final under in inForce.isEmpty ? const <PractitionerEngagement?>[null] : inForce)
        for (final span in under == null || under.hours.isEmpty ? practitioner.hours : under.hours)
          if (span.weekday == day.weekday) (span: span, under: under),
    ];
  }

  /// Why [practitionerId] does not give [serviceId] in [roomId] on [day], as the server names it, or null. One engagement
  /// that takes the room is enough; [under] names the only one that counts. No room asks for the practitioner alone.
  String? refusal(
    String workspaceId, {
    required String serviceId,
    required String practitionerId,
    required String? roomId,
    required DateTime day,
    PractitionerEngagement? under,
  }) {
    final (roomIds: rooms, practitionerIds: teachers) = activityOf(workspaceId, serviceId);
    if (teachers.isNotEmpty && !teachers.contains(practitionerId)) return 'practitioner_activity';
    if (roomId == null) return null;
    if (rooms.isNotEmpty && !rooms.contains(roomId)) return 'room_activity';
    final engagements = under == null
        ? engagementsInForce(engagementsOf(workspaceId, practitionerId), serviceId: serviceId, day: day)
        : [under];
    return engagements.isEmpty || engagements.any((e) => e.takesRoom(roomId)) ? null : 'room_engagement';
  }
}
