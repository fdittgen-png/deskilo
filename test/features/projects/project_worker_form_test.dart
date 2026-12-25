// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who does it, in the forms of time and of an event, and a member on the team: who is offered and in which order, who is
// chosen before anybody chose, what is sent and what is not, a person who left, a list that could not be read, and the
// forms as they were over a server that does not say who does what.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/core/ui/form_choice_controls.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

/// A member of the business; Mia (m-1) is the person who uses the app.
Member _member(String id, {MemberStatus status = MemberStatus.active, bool isKiosk = false}) => Member(
  id: id,
  workspaceId: ws,
  userId: 'u-$id',
  isAdmin: false,
  isOwner: false,
  status: status,
  isKiosk: isKiosk,
);

/// Noah, Lea and Mia at work, the tablet at the door, and Ada, who left.
final _five = [
  _member('m-2'),
  _member('m-4'),
  _member('m-1'),
  _member('m-5', isKiosk: true),
  _member('m-3', status: MemberStatus.exited),
];

/// Mia alone, with the tablet and with Ada, who left.
final _alone = [_member('m-1'), _member('m-5', isKiosk: true), _member('m-3', status: MemberStatus.exited)];

/// An entry as today's server sends it: who does it stands on it, also when that is nobody.
ProjectRow _known(String id, String kind, {String? worker, String? atTime, String? supplier}) => {
  ...entry(id, kind, atTime: atTime, supplier: supplier, sell: kind == 'Event' ? null : 80),
  'worker': worker,
  'done_on': null,
};

/// Opens the work of the project, or the page [at], over [door] for Mia; [members] answers each read of the members.
Future<void> _pump(
  WidgetTester tester,
  FakeProjectDoor door, {
  Future<List<Member>> Function()? members,
  String? at,
}) => pumpProjects(
  tester,
  door,
  at: at ?? Routes.moneyProject('p-1', tab: ProjectTab.work),
  clock: FixedClock(DateTime.utc(2026, 12, 12, 10)),
  more: [
    myMemberProvider.overrideWith((ref) async => _member('m-1')),
    workspaceMembersProvider.overrideWith((ref) => members?.call() ?? Future.value(_five)),
    memberNamesProvider.overrideWith(
      (ref) async => const {'m-1': 'Mia', 'm-2': 'Noah', 'm-3': 'Ada', 'm-4': 'Lea', 'm-5': 'Tablet'},
    ),
  ],
);

Finder _field(String key) => find.byKey(ValueKey('project-field-$key'));

/// Taps the control under [key], brought into view first.
Future<void> _tap(WidgetTester tester, String key) async {
  final it = find.byKey(ValueKey(key));
  await tester.ensureVisible(it);
  await settle(tester);
  await tester.tap(it);
  await settle(tester);
}

/// Types [text] in the field [key].
Future<void> _type(WidgetTester tester, String key, String text) =>
    tester.enterText(find.descendant(of: _field(key), matching: find.byType(TextField)), text);

/// Chooses [choice] in the list [key].
Future<void> _pick(WidgetTester tester, String key, String choice) async {
  await _tap(tester, 'project-field-$key');
  await tester.tap(find.text(choice).last);
  await settle(tester);
}

/// Fills what a time of the project needs beside who does it.
Future<void> _time(WidgetTester tester) async {
  await _tap(tester, 'project-add-time');
  await _type(tester, 'label', 'Design');
  await _type(tester, 'minutes', '1 h');
  await _type(tester, 'sell', '80');
  await settle(tester);
}

/// Opens the form of an event from the list of the projects over [door] and fills it, but for its hour and who does it.
Future<void> _event(WidgetTester tester, FakeProjectDoor door, {Future<List<Member>> Function()? members}) async {
  await _pump(tester, door, members: members, at: Routes.moneyProjects);
  await _tap(tester, 'projects-schedule-event');
  await _pick(tester, 'project', 'Website');
  await _type(tester, 'label', 'Kickoff');
  await _type(tester, 'minutes', '30 min');
  await settle(tester);
}

/// The list of who does it, as drawn.
AppDropdownField<ProjectDoer> _list(WidgetTester tester) => tester.widget(
  find.descendant(of: _field('worker'), matching: find.byType(AppDropdownField<ProjectDoer>)),
);

/// The names offered, in their order.
List<String> _offered(WidgetTester tester) => [for (final (_, name) in _list(tester).items) name];

/// The refusal of who does the entry for [reason].
Refusal _refused(String reason) =>
    Refusal(code: DkCode.dkg11, message: 'refused', details: jsonEncode({'field': 'worker', 'reason': reason}));

void main() {
  testWidgets('a business of one person is not asked who does it, and its forms send nobody', (tester) async {
    final door = FakeProjectDoor();
    await _pump(tester, door, members: () async => _alone);
    await _time(tester);
    expect(_field('worker'), findsNothing);
    await _tap(tester, 'project-editor-save');
    expect(door.callsOf('add').single.$2.containsKey('worker'), isFalse);

    await tester.pumpWidget(const SizedBox());
    await _event(tester, door, members: () async => _alone);
    expect(_field('worker'), findsNothing);
    await _tap(tester, 'project-editor-save');
    expect(door.callsOf('add').last.$2.containsKey('worker'), isFalse);
  });

  testWidgets('time offers the person first, then who is on the project, then the others; nobody who left, no tablet '
      'and not Nobody', (tester) async {
    final door = FakeProjectDoor(entries: [_known('e-1', 'Partner', worker: 'm-4')]);
    await _pump(tester, door);
    await _time(tester);
    expect(find.text('Who does it'), findsOneWidget);
    expect(_offered(tester), ['Mia', 'Lea', 'Noah']);
    expect(_list(tester).value, (member: 'm-1'));
    await _tap(tester, 'project-editor-save');
    expect(door.callsOf('add').single.$2['worker'], 'm-1');

    await _time(tester);
    await _pick(tester, 'worker', 'Lea');
    await _tap(tester, 'project-editor-save');
    expect(door.callsOf('add').last.$2['worker'], 'm-4');
  });

  testWidgets('an event may be nobody\'s and may have no hour; an hour once chosen is taken away again', (tester) async {
    final door = FakeProjectDoor();
    await _event(tester, door);
    expect(_offered(tester), ['Mia', 'Noah', 'Lea', 'Nobody']);
    expect(_list(tester).value, (member: 'm-1'));
    expect(find.text('Start time (optional)'), findsOneWidget);
    await _pick(tester, 'worker', 'Nobody');

    expect(_field('at-remove'), findsNothing);
    await _tap(tester, 'project-field-at');
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(find.text('Start time (optional)'), findsNothing);
    expect(find.byTooltip('Remove the start time'), findsOneWidget);
    await _tap(tester, 'project-field-at-remove');
    expect(find.text('Start time (optional)'), findsOneWidget);
    expect(_field('at-remove'), findsNothing);

    await _tap(tester, 'project-editor-save');
    final filed = door.callsOf('add').single.$2;
    expect((filed['worker'], filed.containsKey('worker'), filed['at_time']), (null, true, null));
  });

  testWidgets('time leaves the calendar again when its hour is taken away', (tester) async {
    final door = FakeProjectDoor();
    await _pump(tester, door);
    await _time(tester);
    await _tap(tester, 'project-field-at');
    await tester.tap(find.text('OK'));
    await settle(tester);
    await _tap(tester, 'project-field-at-remove');
    expect(find.text(en.projectsShowOnCalendar), findsOneWidget);
    await _tap(tester, 'project-editor-save');
    expect(door.callsOf('add').single.$2['at_time'], isNull);
  });

  testWidgets('what a supplier does is nobody\'s of the business: the field goes and nobody is sent', (tester) async {
    final door = FakeProjectDoor();
    await _pump(tester, door);
    await _time(tester);
    await _pick(tester, 'worker', 'Noah');
    await _pick(tester, 'supplier', 'Studio Nord');
    expect(_field('worker'), findsNothing);
    await _type(tester, 'cost', '40');
    await _tap(tester, 'project-editor-save');
    final filed = door.callsOf('add').single.$2;
    expect((filed['supplier'], filed.containsKey('worker')), ('s-1', false));
  });

  for (final (who, members, offered) in [
    ('several people', _five, ['Mia', 'Noah', 'Lea', 'Ada']),
    ('one person', _alone, ['Mia', 'Ada']),
  ]) {
    testWidgets('an event logged as time stays with who it names, also one who left: $who', (tester) async {
      final door = FakeProjectDoor(entries: [_known('e-1', 'Event', worker: 'm-3')]);
      await _pump(tester, door, members: () async => members);
      await _tap(tester, 'project-entry-log-e-1');
      expect(_offered(tester), offered);
      expect(_list(tester).value, (member: 'm-3'));
      await _type(tester, 'sell', '60');
      await _tap(tester, 'project-editor-save');
      expect(door.callsOf('convert').single.$2['worker'], 'm-3');
    });
  }

  testWidgets('an event nobody does is logged by the person who logs it', (tester) async {
    final door = FakeProjectDoor(entries: [_known('e-1', 'Event')]);
    await _pump(tester, door);
    await _tap(tester, 'project-entry-log-e-1');
    expect(_list(tester).value, (member: 'm-1'));
    await _type(tester, 'sell', '60');
    await _tap(tester, 'project-editor-save');
    expect(door.callsOf('convert').single.$2['worker'], 'm-1');
  });

  testWidgets('a person who left meanwhile is said under the field; somebody else is then filed', (tester) async {
    final door = FakeProjectDoor()..failures['add'] = _refused('unknown');
    var members = _five;
    await _pump(tester, door, members: () async => members);
    await _time(tester);
    await _pick(tester, 'worker', 'Noah');
    members = [_member('m-1'), _member('m-4'), _member('m-6')];
    await _tap(tester, 'project-editor-save');
    const gone = 'This person is no longer active here. Choose someone else.';
    expect(find.descendant(of: _field('worker'), matching: find.text(gone)), findsOneWidget);
    // the members were read again: who left is not offered a second time, who came is
    expect(_offered(tester), ['Mia', 'Lea', en.customerWithoutName]);
    expect(_list(tester).value, isNull);
    await _tap(tester, 'project-editor-save');
    expect(door.callsOf('add'), hasLength(1));

    door.failures.clear();
    await _pick(tester, 'worker', 'Lea');
    expect(find.text(gone), findsNothing);
    await _tap(tester, 'project-editor-save');
    expect(door.callsOf('add').last.$2['worker'], 'm-4');
    expect(find.byKey(const ValueKey('project-editor-save')), findsNothing);
  });

  testWidgets('a refusal of who does it is still said where the form does not ask', (tester) async {
    final door = FakeProjectDoor()..failures['add'] = _refused('missing');
    await _pump(tester, door, members: () async => _alone);
    await _time(tester);
    await _tap(tester, 'project-editor-save');
    expect(find.byKey(const ValueKey('form-sheet-error')), findsOneWidget);
    expect(find.text(en.projectsChooseMember), findsNothing);
  });

  testWidgets('members that could not be read are said in the form, and Try again reads them', (tester) async {
    var fails = true;
    final door = FakeProjectDoor();
    await _pump(tester, door, members: () async => fails ? throw StateError('no answer') : _five);
    await _time(tester);
    expect(find.descendant(of: _field('worker'), matching: find.byKey(const ValueKey('read-failure'))), findsOneWidget);
    expect(_offered(tester), ['Mia']);

    fails = false;
    await _tap(tester, 'project-members-retry');
    expect(find.byKey(const ValueKey('read-failure')), findsNothing);
    expect(_offered(tester), ['Mia', 'Noah', 'Lea']);
    await _tap(tester, 'project-editor-save');
    expect(door.callsOf('add').single.$2['worker'], 'm-1');
  });

  testWidgets('over a server that does not say who does what the forms are as they were', (tester) async {
    final door = FakeProjectDoor(entries: [entry('e-1', 'Time')]);
    await _event(tester, door);
    expect(_field('worker'), findsNothing);
    expect(find.text(en.projectsChooseStart), findsOneWidget);
    await _tap(tester, 'project-editor-save');
    expect(find.byKey(const ValueKey('project-time-problem')), findsOneWidget);
    expect(door.callsOf('add'), isEmpty);

    await _tap(tester, 'project-field-at');
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(_field('at-remove'), findsNothing);
    await _tap(tester, 'project-editor-save');
    expect(door.callsOf('add').single.$2.containsKey('worker'), isFalse);
  });

  group('Add to team', () {
    /// Opens the form over [door] and types the role.
    Future<void> open(WidgetTester tester, FakeProjectDoor door, {Future<List<Member>> Function()? members}) async {
      await _pump(tester, door, at: Routes.moneyProject('p-1', tab: ProjectTab.team), members: members);
      await _tap(tester, 'project-team-add');
      await _type(tester, 'label', 'Site manager');
      await settle(tester);
    }

    testWidgets('starts at the members: one of them is chosen and filed with the role', (tester) async {
      final door = FakeProjectDoor();
      await open(tester, door);
      expect(find.byType(AppSegmentedChoice<bool>), findsOneWidget);
      expect(_field('supplier'), findsNothing);
      expect(_offered(tester), ['Noah', 'Lea', 'Mia']);

      await _tap(tester, 'project-editor-save');
      expect(find.descendant(of: _field('worker'), matching: find.text('Select a member')), findsOneWidget);
      expect(door.callsOf('add'), isEmpty);

      await _pick(tester, 'worker', 'Noah');
      await _tap(tester, 'project-editor-save');
      final filed = door.callsOf('add').single.$2;
      expect((filed['kind'], filed['label'], filed['worker'], filed['supplier']), ('Partner', 'Site manager', 'm-2', null));
    });

    testWidgets('a supplier is chosen instead, and one is needed then', (tester) async {
      final door = FakeProjectDoor();
      await open(tester, door);
      await _pick(tester, 'worker', 'Noah');
      await _tap(tester, 'project-team-supplier');
      expect(_field('worker'), findsNothing);
      await _tap(tester, 'project-editor-save');
      expect(find.text(en.projectsChooseSupplier), findsOneWidget);
      expect(door.callsOf('add'), isEmpty);

      await _pick(tester, 'supplier', 'Studio Nord');
      await _tap(tester, 'project-editor-save');
      final filed = door.callsOf('add').single.$2;
      expect((filed['supplier'], filed.containsKey('worker')), ('s-1', false));
    });

    testWidgets('back at the members the supplier chosen before is not sent', (tester) async {
      final door = FakeProjectDoor();
      await open(tester, door);
      await _tap(tester, 'project-team-supplier');
      await _pick(tester, 'supplier', 'Studio Nord');
      await _tap(tester, 'project-team-member');
      await _pick(tester, 'worker', 'Lea');
      await _tap(tester, 'project-editor-save');
      final filed = door.callsOf('add').single.$2;
      expect((filed['supplier'], filed['worker']), (null, 'm-4'));
    });

    testWidgets('one person alone, and an older server, take a supplier only', (tester) async {
      await open(tester, FakeProjectDoor(), members: () async => _alone);
      expect(find.byType(AppSegmentedChoice<bool>), findsNothing);
      expect(_field('supplier'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await open(tester, FakeProjectDoor(entries: [entry('e-1', 'Time')]));
      expect(find.byType(AppSegmentedChoice<bool>), findsNothing);
      expect(_field('supplier'), findsOneWidget);
    });

    testWidgets('members that could not be read are said, Try again reads them, and a supplier can be had meanwhile', (
      tester,
    ) async {
      var fails = true;
      await open(
        tester,
        FakeProjectDoor(),
        members: () async => fails ? throw StateError('no answer') : _five,
      );
      expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
      await _tap(tester, 'project-team-supplier');
      expect(find.byKey(const ValueKey('read-failure')), findsNothing);
      await _tap(tester, 'project-team-member');
      fails = false;
      await _tap(tester, 'project-members-retry');
      expect(_offered(tester), ['Noah', 'Lea', 'Mia']);
    });
  });
}
