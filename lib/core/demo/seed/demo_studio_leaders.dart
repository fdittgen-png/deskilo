// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who leads Studio Brighton's Pilates Mat on Thursdays at 12:30: Dalia leads it, Emil, who gives that class too, teaches
// beside her, and Ada, who owns the studio, organises it: she welcomes the people and gives no service. Emil has no class,
// no appointment and no room at that time. Nobody is paid or owed anything more for it. Its next date can be booked and has
// a roster, still empty, so that every page that names the leaders of a class shows the three of them.

import 'demo_course_features.dart';

/// Ada among the studio's practitioners: she organises and gives no service. She did not ask to be shown, so the public
/// list of classes leaves her out.
const demoStudioOrganiser = SessionPractitioner(
  id: 'demo-studio-ada',
  displayName: 'Ada Lindqvist',
  linkedToMember: true,
  memberId: 'member-1',
);

/// The leaders of that class, its lead first.
const demoStudioThursdayLeaders = [
  SessionLeader('demo-studio-dalia'),
  SessionLeader('demo-studio-emil'),
  SessionLeader('demo-studio-ada', role: LeaderRole.organiser),
];

/// When it is, how long it lasts and how many places it has, as the timetable says.
const demoStudioThursdayMat = (startMinute: 12 * 60 + 30, minutes: 45, places: 8);

/// Who leads a session, [leaders], by the names of [practitioners], as the server names them: everybody to whoever runs
/// the services or books for anybody ([everyone]), to a member only who agreed to be shown, the lead as the others. Empty
/// for one its practitioner gives alone.
List<SessionLeader> demoNamedLeaders(
  Iterable<SessionLeader> leaders,
  Iterable<SessionPractitioner> practitioners, {
  required bool everyone,
}) {
  final people = {for (final p in practitioners) p.id: p};
  return [
    for (final l in leaders)
      if (people[l.practitionerId] case final p? when everyone || p.publicConsent)
        SessionLeader(l.practitionerId, role: l.role, name: p.displayName),
  ];
}

/// Who holds the place an accepted request gave in the studio's class on request.
const demoStudioInversionsMember = 'brighton-customer-hughes';
