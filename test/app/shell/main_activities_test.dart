// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4620 -- the main activities as a table: features x role -> the first section of the menu, in the role's order, the
// same whatever the kind of business.
import 'package:deskilo/app/shell/main_activities.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _P = WorkspacePermission;
typedef _F = WorkspaceFeature;
typedef _A = MainActivity;

const _member = {_P.makeReservations, _P.viewCalendar, _P.useMessages};
const _clerk = {..._member, _P.manageReservations, _P.issueInvoices};
const _studioStaff = {_P.viewCalendar, _P.makeReservations, _P.manageServices};
const _owner = {
  ..._clerk,
  _P.manageServices,
  _P.workspaceSettings,
  _P.manageMembers,
};

const _places = {_F.placeBooking, _F.calendarTab, _F.workspaceOverview};
const _studio = {_F.sessions, _F.calendarTab, _F.workspaceOverview};
const _both = {
  _F.placeBooking,
  _F.sessions,
  _F.calendarTab,
  _F.workspaceOverview,
  _F.counterReceipts,
};

void main() {
  test('each role is read from what it may do', () {
    expect(menuRoleOf(_member), MenuRole.member);
    expect(menuRoleOf(_clerk), MenuRole.staff);
    expect(menuRoleOf(_studioStaff), MenuRole.staff);
    expect(menuRoleOf(_owner), MenuRole.owner);
  });

  final table =
      <
        (
          String,
          Set<WorkspaceFeature>,
          Set<WorkspacePermission>,
          List<MainActivity>,
        )
      >[
        ('member, places', _places, _member, [_A.reserve, _A.calendar]),
        ('member, studio', _studio, _member, [_A.calendar, _A.classes]),
        (
          'member, places and classes',
          _both,
          _member,
          [_A.reserve, _A.calendar, _A.classes],
        ),
        ('clerk, places', _places, _clerk, [_A.calendar, _A.reserve]),
        (
          'clerk, places, classes and a till',
          _both,
          _clerk,
          [_A.calendar, _A.reserve, _A.classes, _A.till],
        ),
        ('studio staff', _studio, _studioStaff, [_A.calendar, _A.classes]),
        (
          'owner, places',
          _places,
          _owner,
          [_A.overview, _A.calendar, _A.reserve],
        ),
        (
          'owner, everything',
          _both,
          _owner,
          [_A.overview, _A.calendar, _A.reserve, _A.classes, _A.till],
        ),
        ('owner, nothing on', const {}, _owner, []),
      ];
  for (final (name, features, permissions, expected) in table) {
    test('$name: ${expected.map((a) => a.name).join(', ')}', () {
      final got = mainActivitiesFor(features, permissions);
      expect(got, expected);
      expect(got.toSet(), hasLength(got.length), reason: 'no activity twice');
    });
  }

  test('an activity shows only while its page is open to the person', () {
    expect(mainActivitiesFor(_both, {_P.viewCalendar}), [_A.calendar]);
    expect(mainActivitiesFor(_both, const {}), isEmpty);
    expect(mainActivitiesFor(_both.difference({_F.calendarTab}), _member), [
      _A.reserve,
      _A.classes,
    ]);
  });

  test('a flag outside the activities neither hides nor moves one', () {
    for (final extra in WorkspaceFeature.values) {
      if (_A.values.any((a) => _activityFeatures[a]!.contains(extra))) continue;
      expect(
        mainActivitiesFor({..._both, extra}, _owner),
        mainActivitiesFor(_both, _owner),
        reason: extra.name,
      );
    }
  });

  test(
    'the classes open the timetable for the staff and the booking for a member',
    () {
      expect(classesOpenTimetable(_studioStaff), isTrue);
      expect(classesOpenTimetable(_member), isFalse);
    },
  );
}

const _activityFeatures = {
  _A.overview: {_F.workspaceOverview},
  _A.reserve: {_F.placeBooking},
  _A.calendar: {_F.calendarTab},
  _A.classes: {_F.sessions},
  _A.till: {_F.counterReceipts},
};
