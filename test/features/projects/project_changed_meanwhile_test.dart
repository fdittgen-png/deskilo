// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two people change one project: what each changed stands, and only a field both gave another value is said in the form,
// with the way out beside it. A person's own save whose answer was lost is never taken for somebody else's. The server is
// the Demo's own book.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

const _phone = Size(390, 844), _desk = Size(1440, 900);

/// The answer of a connection that broke off.
final _dropped = Exception('SocketException: Connection reset by peer');

const _projectChanged = Refusal(
  code: DkCode.dk409,
  message: 'the project changed',
  details: '{"reason": "project_changed"}',
);

final _error = find.byKey(const ValueKey('form-sheet-error'));
final _save = find.byKey(const ValueKey('project-editor-save'));
final _loadAgain = find.byKey(const ValueKey('project-load-again'));

/// The book with the project "Website": 10 hours, a budget of 1000, at its first revision.
Future<LossyDoor> _book() async {
  final door = LossyDoor();
  await door.server(ws, 'create', {...project(), 'budget': '1000'});
  return door;
}

/// The project as the book holds it.
Future<ProjectRow> _held(LossyDoor door) async => (await door.held('projects')).single;

/// Somebody else gives the project [values]; the form that is open hears nothing.
Future<void> _somebodyElse(LossyDoor door, ProjectRow values) async =>
    door.server(ws, 'update', {...await _held(door), ...values});

/// Taps the control under [key], brought into view first.
Future<void> _tap(WidgetTester tester, String key) async {
  final it = find.byKey(ValueKey(key));
  await tester.ensureVisible(it);
  await settle(tester);
  await tester.tap(it);
  await settle(tester);
}

/// Opens the project of [door] and its form, and forgets the calls so far.
Future<void> _edit(WidgetTester tester, FakeProjectDoor door, {Size size = _phone}) async {
  await pumpProjects(tester, door, size: size);
  await tester.tap(find.text('Website').first);
  await settle(tester);
  await _tap(tester, 'project-edit');
  door.calls.clear();
}

Finder _field(String field) =>
    find.descendant(of: find.byKey(ValueKey('project-field-$field')), matching: find.byType(TextField));

Future<void> _type(WidgetTester tester, String field, String text) => tester.enterText(_field(field), text);

/// What stands in [field] of the form.
String _typed(WidgetTester tester, String field) => tester.widget<TextField>(_field(field)).controller!.text;

Future<void> _press(WidgetTester tester) => _tap(tester, 'project-editor-save');

/// The names of the calls so far, in their order.
List<String> _ops(FakeProjectDoor door) => [
  for (final (op, _) in door.calls)
    // the figures and the documents of the page behind the form are reads of their own
    if (op != 'overview' && op != 'documents') op,
];

/// The revisions the saves so far named.
List<Object?> _revisions(FakeProjectDoor door) => [for (final c in door.callsOf('update')) c.$2['expected_revision']];

/// What the form says when somebody else changed [fields] too.
String _told(String fields) =>
    'Meanwhile somebody else changed: $fields. Nothing was saved; what you typed is still here.';

void main() {
  testWidgets('an ordinary save is one call, which names the state it was opened on', (tester) async {
    final door = await _book();
    await _edit(tester, door);
    await _type(tester, 'hours', '20');
    await _press(tester);
    expect(_save, findsNothing);
    expect(_ops(door), ['update', 'projects'], reason: 'the read is the page behind the form');
    expect(_revisions(door), [1]);
    expect((await _held(door))['hours'], 20);
  });

  for (final (name, size) in [('phone', _phone), ('desk', _desk)]) {
    testWidgets('on a $name, two people change different fields: both stand, and nothing is said', (tester) async {
      final door = await _book();
      await _edit(tester, door, size: size);
      await _type(tester, 'hours', '20');
      await _somebodyElse(door, {'budget': '1500', 'title': 'Shop'});
      await _press(tester);
      expect(_error, findsNothing);
      expect(_save, findsNothing);
      final held = await _held(door);
      expect((held['title'], held['hours'], held['budget'].toString()), ('Shop', 20, '1500'));
      expect(_revisions(door), [1, 2], reason: 'one refusal');
    });

    testWidgets('on a $name, both change the budget: it is said, nothing is saved, and Save again files it', (
      tester,
    ) async {
      final door = await _book();
      await _edit(tester, door, size: size);
      await _type(tester, 'budget', '1200');
      await _somebodyElse(door, {'budget': '1500', 'title': 'Shop'});
      await _press(tester);
      expect(find.text(_told('Budget before VAT')), findsOneWidget);
      expect(_loadAgain, findsOneWidget);
      expect(_typed(tester, 'budget'), '1200');
      expect((await _held(door))['budget'].toString(), '1500');

      await _press(tester);
      expect(_save, findsNothing);
      final held = await _held(door);
      expect((held['title'], held['budget'].toString()), ('Shop', '1200'));
    });
  }

  testWidgets('every field both changed is named, in the order of the form', (tester) async {
    final door = await _book();
    await _edit(tester, door);
    await _type(tester, 'budget', '1200');
    await _type(tester, 'hours', '20');
    await _type(tester, 'label', 'Webshop');
    await _somebodyElse(door, {'budget': '1500', 'hours': 30});
    await _press(tester);
    expect(find.text(_told('Planned hours, Budget before VAT')), findsOneWidget);
  });

  testWidgets('both gave the field the same value: nothing is said', (tester) async {
    final door = await _book();
    await _edit(tester, door);
    await _type(tester, 'budget', '1500.00');
    await _type(tester, 'hours', '20');
    await _somebodyElse(door, {'budget': '1500'});
    await _press(tester);
    expect(_save, findsNothing);
    expect((await _held(door))['hours'], 20);
  });

  testWidgets('told once, a value typed back to the one of before is filed too', (tester) async {
    final door = await _book();
    await _edit(tester, door);
    await _type(tester, 'budget', '1200');
    await _somebodyElse(door, {'budget': '1500'});
    await _press(tester);
    await _type(tester, 'budget', '1000');
    await _press(tester);
    expect(_save, findsNothing);
    expect((await _held(door))['budget'].toString(), '1000');
  });

  testWidgets('changed once more after it was said: it is said again', (tester) async {
    final door = await _book();
    await _edit(tester, door);
    await _type(tester, 'budget', '1200');
    await _somebodyElse(door, {'budget': '1500'});
    await _press(tester);
    await _somebodyElse(door, {'budget': '1600'});
    await _press(tester);
    expect(find.text(_told('Budget before VAT')), findsOneWidget);
    expect((await _held(door))['budget'].toString(), '1600');
  });

  testWidgets('Load the project again shows what stands now, and a further change is saved on it', (tester) async {
    final door = await _book();
    await _edit(tester, door);
    await _type(tester, 'budget', '1200');
    await _type(tester, 'hours', '20');
    await _somebodyElse(door, {'budget': '1500', 'title': 'Shop', 'ends': '2027-01-20'});
    await _press(tester);
    // what is typed stays until the person asks, also a day that is none
    await _type(tester, 'day', '99/99/2026');
    expect(find.text('Load the project again'), findsOneWidget);
    await _tap(tester, 'project-load-again');
    expect(_error, findsNothing);
    expect(
      [
        for (final f in ['label', 'budget', 'hours', 'day', 'end']) _typed(tester, f),
      ],
      ['Shop', '1500', '10', '11/1/2026', '1/20/2027'],
    );

    await _type(tester, 'hours', '12');
    await _press(tester);
    expect(_save, findsNothing);
    final held = await _held(door);
    expect((held['title'], held['hours'], held['budget'].toString()), ('Shop', 12, '1500'));
    expect(_revisions(door), [1, 2]);
  });

  testWidgets('a project that cannot be loaded again keeps what was typed, and offers it once more', (tester) async {
    final door = await _book();
    await _edit(tester, door);
    await _type(tester, 'budget', '1200');
    await _somebodyElse(door, {'budget': '1500'});
    await _press(tester);
    door.failures['projects'] = _dropped;
    await _tap(tester, 'project-load-again');
    expect(_error, findsOneWidget);
    expect(_typed(tester, 'budget'), '1200');
    door.failures.clear();
    await _tap(tester, 'project-load-again');
    expect(_typed(tester, 'budget'), '1500');
  });

  testWidgets('the answer was lost and Save is pressed again: one change, and the form closes', (tester) async {
    final door = await _book();
    door.lost['update'] = 1;
    await _edit(tester, door);
    await _type(tester, 'budget', '1200');
    await _press(tester);
    expect(find.text(en.projectsNoAnswer), findsOneWidget);
    await _press(tester);
    expect(_save, findsNothing);
    final held = await _held(door);
    expect((held['budget'].toString(), held['revision']), ('1200', 2));
    expect(_ops(door), ['update', 'update', 'projects']);
  });

  for (final (what, typed) in [('another value', '1300'), ('the value of before', '1000')]) {
    testWidgets('the answer was lost, then $what is typed: it stands, and nobody is told of a stranger', (
      tester,
    ) async {
      final door = await _book();
      door.lost['update'] = 1;
      await _edit(tester, door);
      await _type(tester, 'budget', '1200');
      await _press(tester);
      await _type(tester, 'budget', typed);
      await _press(tester);
      expect(_error, findsNothing);
      expect(_save, findsNothing);
      expect((await _held(door))['budget'].toString(), typed);
      expect(_revisions(door), [1, 1, 1, 2]);
    });
  }

  testWidgets('a save that never arrived: the new values go alone', (tester) async {
    final door = await _book();
    await _edit(tester, door);
    await _type(tester, 'budget', '1200');
    door.failures['update'] = _dropped;
    await _press(tester);
    door.failures.clear();
    await _type(tester, 'budget', '1300');
    await _press(tester);
    expect(_save, findsNothing);
    expect(_revisions(door), [1, 1]);
    final held = await _held(door);
    expect((held['budget'].toString(), held['revision']), ('1300', 2));
  });

  testWidgets('two answers lost in a row: the last values stand', (tester) async {
    final door = await _book();
    door.lost['update'] = 1;
    await _edit(tester, door);
    await _type(tester, 'budget', '1200');
    await _press(tester);
    door.failures['update'] = _dropped;
    await _type(tester, 'budget', '1300');
    await _press(tester);
    door.failures.clear();
    await _type(tester, 'budget', '1400');
    await _press(tester);
    expect(_save, findsNothing);
    expect((await _held(door))['budget'].toString(), '1400');
  });

  testWidgets('the answer was lost and somebody else changed the name: the new value and the name stand', (
    tester,
  ) async {
    final door = await _book();
    door.lost['update'] = 1;
    await _edit(tester, door);
    await _type(tester, 'budget', '1200');
    await _press(tester);
    await _somebodyElse(door, {'title': 'Shop'});
    await _type(tester, 'budget', '1300');
    await _press(tester);
    expect(_error, findsNothing);
    final held = await _held(door);
    expect((held['title'], held['budget'].toString()), ('Shop', '1300'));
  });

  testWidgets('the answer was lost and somebody else changed the same field: that is said', (tester) async {
    final door = await _book();
    door.lost['update'] = 1;
    await _edit(tester, door);
    await _type(tester, 'budget', '1200');
    await _press(tester);
    await _somebodyElse(door, {'budget': '1500'});
    await _type(tester, 'budget', '1300');
    await _press(tester);
    expect(find.text(_told('Budget before VAT')), findsOneWidget);
    expect((await _held(door))['budget'].toString(), '1500');
  });

  testWidgets('the project is gone: the form says so and offers nothing to load', (tester) async {
    final door = FakeProjectDoor(
      projects: [
        {...project(), 'revision': 3},
      ],
    )..failures['update'] = _projectChanged;
    await _edit(tester, door);
    door.projects.clear();
    await _press(tester);
    expect(find.descendant(of: _error, matching: find.text(en.projectsGone)), findsOneWidget);
    expect(_loadAgain, findsNothing);

    door.failures['update'] = Refusal(
      code: DkCode.dkg11,
      message: 'unknown project',
      details: jsonEncode({'field': 'project', 'reason': 'unknown'}),
    );
    await _press(tester);
    expect(find.descendant(of: _error, matching: find.text(en.projectsGone)), findsOneWidget);
  });

  testWidgets('refused every time: the form gives up and says so', (tester) async {
    final door = FakeProjectDoor(
      projects: [
        {...project(), 'revision': 3},
      ],
    )..failures['update'] = _projectChanged;
    await _edit(tester, door);
    await _press(tester);
    expect(find.text(en.refusalChangedMeanwhile), findsOneWidget);
    expect(door.callsOf('update').length, lessThan(5));
  });

  testWidgets('an older server is asked as before: the project is read, then sent whole', (tester) async {
    final door = FakeProjectDoor();
    await _edit(tester, door);
    await _type(tester, 'hours', '20');
    door.projects[0] = {...project(), 'budget': 1500};
    await _press(tester);
    expect(_ops(door), ['projects', 'update', 'projects']);
    final filed = door.callsOf('update').single.$2;
    expect(filed.containsKey('expected_revision'), isFalse);
    expect((filed['hours'], filed['budget']), (20, '1500'));
  });
}
