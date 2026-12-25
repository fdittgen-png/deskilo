// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A save whose answer was lost: the app asks once more by itself, and what is filed is there once with the last values
// typed. The server is the Demo's own book, behind a connection that drops answers after the work was done.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_projects.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

/// The Demo's book behind a connection that loses the next [lost] answers of an operation: the work is done, the app
/// hears nothing.
class _LossyDoor extends FakeProjectDoor {
  _LossyDoor() : super(projects: [], entries: []);

  final _server = demoProjects(
    () => throw StateError('no sales in this test'),
    () => throw StateError('no purchases in this test'),
  );
  final lost = <String, int>{};

  /// What the book holds under [list] ('projects' or 'entries').
  Future<List<ProjectRow>> held(String list) async => (await _server(ws, 'list', {}))[list]! as List<ProjectRow>;

  @override
  Future<ProjectRow> call(String w, String op, ProjectRow data) async {
    calls.add((op, data));
    if (failures[op] case final error?) throw error;
    final answer = await _server(w, op, data);
    final open = lost[op] ?? 0;
    if (open == 0) return answer;
    lost[op] = open - 1;
    throw Exception('SocketException: Connection reset by peer');
  }
}

/// A refusal in the server's words.
Refusal _refusal(String code, Map<String, Object?> detail) =>
    Refusal(code: code, message: 'refused', details: jsonEncode(detail));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await settle(tester);
}

Future<void> _type(WidgetTester tester, String field, String text) => tester.enterText(
  find.descendant(of: find.byKey(ValueKey('project-field-$field')), matching: find.byType(TextField)),
  text,
);

/// The new project's form, filled and not yet saved.
Future<void> _newProject(WidgetTester tester, FakeProjectDoor door) async {
  await pumpProjects(tester, door);
  await _tap(tester, 'projects-new');
  await _type(tester, 'label', 'Website');
  await _tap(tester, 'project-field-customer');
  await tester.tap(find.text('Atelier Lumi').last);
  await settle(tester);
}

/// The page of a project, with the form of a new time filled and not yet saved.
Future<void> _newTime(WidgetTester tester, _LossyDoor door) async {
  await door._server(ws, 'create', {...project(), 'budget': '1000'});
  await pumpProjects(tester, door, at: '${Routes.moneyProjects}/p-1');
  await _tap(tester, 'project-add-time');
  await _type(tester, 'label', 'Design');
  await _type(tester, 'minutes', '2 h');
  await _type(tester, 'sell', '80');
}

final _error = find.byKey(const ValueKey('form-sheet-error'));
const _unknown = 'No answer came, so we do not know whether this was saved. Try again: nothing is saved twice.';

void main() {
  testWidgets('a project whose answer is lost once is there once, and no message is shown', (tester) async {
    final door = _LossyDoor()..lost['create'] = 1;
    await _newProject(tester, door);
    await _tap(tester, 'project-editor-save');

    expect(_error, findsNothing);
    expect(find.byKey(const ValueKey('project-editor-save')), findsNothing);
    final sent = door.callsOf('create');
    expect(sent, hasLength(2));
    expect(sent.first.$2, sent.last.$2);
    expect(await door.held('projects'), hasLength(1));
  });

  testWidgets('lost twice the form stays and says so; Save then files one project', (tester) async {
    final door = _LossyDoor()..lost['create'] = 2;
    await _newProject(tester, door);
    await _tap(tester, 'project-editor-save');
    expect(find.text(_unknown), findsOneWidget);
    expect(find.text('Website'), findsWidgets);

    await _tap(tester, 'project-editor-save');
    expect(find.byKey(const ValueKey('project-editor-save')), findsNothing);
    expect(await door.held('projects'), hasLength(1));
  });

  testWidgets('a project changed in between stands once, with the last values', (tester) async {
    final door = _LossyDoor()..lost.addAll({'create': 2, 'update': 1});
    await _newProject(tester, door);
    await _tap(tester, 'project-editor-save');
    await _type(tester, 'label', 'Shop');
    await _tap(tester, 'project-editor-save');
    expect(_error, findsOneWidget, reason: 'the change itself got no answer');

    // back to the first name: the first request would be answered as done, and the name would stay "Shop"
    await _type(tester, 'label', 'Website');
    await _tap(tester, 'project-editor-save');
    expect(_error, findsNothing);
    expect([for (final p in await door.held('projects')) p['title']], ['Website']);
  });

  testWidgets('a time: lost once, lost twice and saved again is one entry', (tester) async {
    final door = _LossyDoor()..lost['add'] = 1;
    await _newTime(tester, door);
    await _tap(tester, 'project-editor-save');
    expect(find.byKey(const ValueKey('project-editor-save')), findsNothing);
    expect(await door.held('entries'), hasLength(1));

    door.lost['add'] = 2;
    await _tap(tester, 'project-add-time');
    await _type(tester, 'label', 'Review');
    await _type(tester, 'minutes', '1 h');
    await _type(tester, 'sell', '80');
    await _tap(tester, 'project-editor-save');
    expect(find.text(_unknown), findsOneWidget);
    await _tap(tester, 'project-editor-save');
    expect([for (final e in await door.held('entries')) e['label']], ['Review', 'Design']);
  });

  testWidgets('a time changed in between, back and forth, stands once with the last values', (tester) async {
    final door = _LossyDoor()..lost.addAll({'add': 2, 'remove': 2});
    await _newTime(tester, door);
    await _tap(tester, 'project-editor-save');
    await _type(tester, 'sell', '95');
    await _tap(tester, 'project-editor-save');
    expect(find.text(_unknown), findsOneWidget);
    expect(await door.held('entries'), isEmpty, reason: 'taken out, the answer lost');

    await _type(tester, 'sell', '80');
    await _tap(tester, 'project-editor-save');
    expect(_error, findsNothing);
    final held = await door.held('entries');
    expect(held, hasLength(1));
    expect(held.single['sell'], 80);
  });

  testWidgets('an entry that is on a document already is not doubled: the form says so', (tester) async {
    final door = _LossyDoor()..lost['add'] = 2;
    await _newTime(tester, door);
    await _tap(tester, 'project-editor-save');
    door.failures['remove'] = _refusal(DkCode.dkg11, {'field': 'op', 'reason': 'invalid'});
    await _type(tester, 'sell', '95');
    await _tap(tester, 'project-editor-save');
    expect(
      find.text('This entry was saved before and is already on an invoice or a bill. Your change was not saved.'),
      findsOneWidget,
    );
    expect(await door.held('entries'), hasLength(1));
  });

  testWidgets('an event somebody else logged as time: the book is read again and the form says so', (tester) async {
    final door = FakeProjectDoor(entries: [entry('e-1', 'Event', sell: null, atTime: '2026-12-12T09:00:00Z')])
      ..failures['convert'] = _refusal(DkCode.dk409, {'reason': 'event_changed'});
    await pumpProjects(tester, door, at: '${Routes.moneyProjects}/p-1');
    await tester.tap(find.text(en.projectsLogTime));
    await settle(tester);
    await _type(tester, 'sell', '80');
    final reads = door.callsOf('list').length;
    await _tap(tester, 'project-editor-save');
    expect(find.text('This event is already logged as time.'), findsOneWidget);
    expect(door.callsOf('list').length, greaterThan(reads));
  });

  testWidgets('what the server refuses by name stands at its field', (tester) async {
    final door = FakeProjectDoor(projects: [])
      ..failures['create'] = _refusal(DkCode.dkg11, {'field': 'budget', 'reason': 'precision', 'digits': 0});
    await _newProject(tester, door);
    await _tap(tester, 'project-editor-save');
    expect(_error, findsNothing);
    expect(find.text('Enter a positive whole amount'), findsOneWidget);
    expect(door.callsOf('create'), hasLength(1), reason: 'a refusal is an answer');
  });

  testWidgets('the invoice is asked for under one id until an answer came', (tester) async {
    final door = FakeProjectDoor(entries: [entry('t-1', 'Time')])
      ..failures['invoice'] = Exception('SocketException: Connection reset by peer');
    await pumpProjects(tester, door, at: '${Routes.moneyProjects}/p-1');
    await _tap(tester, 'project-invoice');
    expect(find.text(_unknown), findsOneWidget);
    String? id(int i) => door.callsOf('invoice')[i].$2['request_id'] as String?;
    expect(door.callsOf('invoice'), hasLength(2));
    expect(id(0), isNotNull);
    expect(id(1), id(0));

    door.failures['invoice'] = _refusal(DkCode.dkg11, {'field': 'entries', 'reason': 'none_open'});
    await _tap(tester, 'project-invoice');
    expect(id(2), id(0));
    await _tap(tester, 'project-invoice');
    expect(id(3), isNot(id(0)), reason: 'an answer came: the next press is a request of its own');
  });
}
