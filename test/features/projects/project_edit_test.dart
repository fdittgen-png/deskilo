// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A project is changed on the form it was created with: Edit project opens
// that form filled with the project's values, and saving files the change
// under the project's id. A refusal of the server keeps the sheet open with
// what was typed; dates that leave entries outside say how many. A category text kept from before that names no service
// category stays in the field, which asks for a category, and is filed again as it was when none is picked. On a desk and on a phone.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';


Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await settle(tester);
}

Finder _field(String field) => find.descendant(
  of: find.byKey(ValueKey('project-field-$field')),
  matching: find.byType(TextField),
);

/// Opens project p-1 of [door] and its form, at [size].
Future<void> _openEdit(
  WidgetTester tester,
  FakeProjectDoor door, {
  Size size = const Size(900, 1600),
}) async {
  await pumpProjects(tester, door, size: size);
  await tester.tap(find.text('Website'));
  await settle(tester);
  await _tap(tester, 'project-edit');
}

void main() {
  for (final (name, size) in [
    ('desk', const Size(900, 1600)),
    ('phone', const Size(390, 844)),
  ]) {
    testWidgets('on a $name, Edit project opens the creation form filled and '
        'files the change; a refusal keeps the sheet open', (tester) async {
      final door = FakeProjectDoor();
      await _openEdit(tester, door, size: size);

      expect(find.text(en.projectsEditProject), findsWidgets);
      expect(tester.widget<TextField>(_field('label')).controller!.text, 'Website');
      expect(tester.widget<TextField>(_field('budget')).controller!.text, '1000');
      expect(tester.widget<TextField>(_field('hours')).controller!.text, '10');
      expect(find.text('Choose a category'), findsNothing);

      await tester.enterText(_field('label'), 'Website relaunch');
      door.refused.add('update');
      await _tap(tester, 'project-editor-save');
      expect(find.byKey(const ValueKey('form-sheet-error')), findsOneWidget);
      expect(find.text(en.projectsChangeRefused), findsOneWidget);
      expect(tester.widget<TextField>(_field('label')).controller!.text, 'Website relaunch');

      door.refused.clear();
      await _tap(tester, 'project-editor-save');
      final filed = door.callsOf('update').last.$2;
      expect(filed['id'], 'p-1');
      expect(filed['title'], 'Website relaunch');
      expect(filed['category_id'], designCategory);
      expect(filed['category'], 'Design');
      expect(filed['customer'], 'c-1');
      expect(filed['starts'], '2026-11-01');
      expect(filed['hours'], 10);
      expect(filed['budget'], '1000');
      expect(door.callsOf('create'), isEmpty);
      expect(find.byKey(const ValueKey('project-editor-save')), findsNothing);
    });
  }

  testWidgets('dates that leave entries outside are refused with how many, '
      'and the sheet stays open', (tester) async {
    final door = FakeProjectDoor()
      ..failures['update'] = const Refusal(
        code: DkCode.dkg11,
        message: 'entries lie outside the project dates',
        details: '{"field": "day", "reason": "outside_project", "entries": 3}',
      );
    await _openEdit(tester, door);

    await _tap(tester, 'project-editor-save');
    expect(find.byKey(const ValueKey('form-sheet-error')), findsOneWidget);
    expect(find.text(en.projectsEntriesOutside(3)), findsOneWidget);
    expect(
      find.text('3 entries fall outside the new dates: move them first.'),
      findsOneWidget,
    );
    expect(find.text(en.projectsChangeRefused), findsNothing);
    expect(find.byKey(const ValueKey('project-editor-save')), findsOneWidget);
  });

  testWidgets('a kept text that names no category stays in the field, which asks for a category, '
      'and is filed again as it was when none is picked', (tester) async {
    final door = FakeProjectDoor(
      projects: [project(category: 'Mentoring', categoryId: null)],
    );
    await _openEdit(tester, door);

    Finder said(String text) => find.descendant(
      of: find.byKey(const ValueKey('project-field-category')),
      matching: find.text(text),
    );
    expect(said('Mentoring'), findsOneWidget);
    expect(said('Choose a category'), findsOneWidget);

    // tapping the name itself chooses nothing
    await _tap(tester, 'project-field-category');
    await tester.tap(find.text('Mentoring').last);
    await settle(tester);
    expect(said('Mentoring'), findsOneWidget);

    await _tap(tester, 'project-editor-save');
    final filed = door.callsOf('update').single.$2;
    expect(filed['category'], 'Mentoring');
    expect(filed['category_id'], isNull);
  });

  testWidgets('picking a category replaces the kept text', (tester) async {
    final door = FakeProjectDoor(
      projects: [project(category: 'Mentoring', categoryId: null)],
    );
    await _openEdit(tester, door);

    await _tap(tester, 'project-field-category');
    await tester.tap(find.text('Review').last);
    await settle(tester);
    expect(find.text('Mentoring'), findsNothing);
    expect(find.text('Choose a category'), findsNothing);

    await _tap(tester, 'project-editor-save');
    final filed = door.callsOf('update').single.$2;
    expect(filed['category'], 'Review');
    expect(filed['category_id'], isNot(designCategory));
    expect(filed['category_id'], isNotNull);
  });
}
