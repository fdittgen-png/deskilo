// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The projects page as a person who issues invoices uses it: the list and an
// open project read from the projects door, a failed read said with Try
// again (never shown as no projects), and each action on an entry — make its
// drafts, remove it, open its invoice or bill — the server's decision, a
// refusal said instead of shown as done. The projects button names a day's
// scheduled entries and stays away from a person who does not issue invoices.
// A category kept from before that names no service category is marked so.
import 'package:deskilo/core/ui/async_read_body.dart';
import 'package:deskilo/features/projects/presentation/project_button.dart';
import 'package:deskilo/features/projects/presentation/projects_screen.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

const _screen = ProjectsScreen(workspaceId: ws);

Future<void> _openProject(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('project-p-1')));
  await settle(tester);
}

void main() {
  testWidgets('the list reads the projects; an open one shows its figures '
      'and entries', (tester) async {
    final door = FakeProjectDoor(
      entries: [entry('t-1', 'Time'), entry('s-1', 'Sale', sell: 50)],
    );
    await pumpProjects(tester, _screen, door);

    expect(find.text(en.projectsTitle('EUR')), findsOneWidget);
    expect(find.text('Website'), findsOneWidget);
    expect(
      find.text(
        en.projectsListLine('Design', 'Atelier Lumi', '2026-11-01', '…'),
      ),
      findsOneWidget,
    );

    await _openProject(tester);
    expect(
      find.text(en.projectsProgress('1.50', '10', '170.00', '1000')),
      findsOneWidget,
    );
    expect(find.text(en.projectsEntryTitle('Time', 'Design')), findsOneWidget);
    expect(
      find.text(en.projectsAddKind(en.projectsKindPartner)),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('projects-all')));
    await settle(tester);
    expect(find.byKey(const ValueKey('project-p-1')), findsOneWidget);
  });

  testWidgets('a category kept from before that names no service category '
      'shows as not a category', (tester) async {
    final door = FakeProjectDoor(
      projects: [project(category: 'Mentoring', categoryId: null)],
    );
    await pumpProjects(tester, _screen, door);
    final shown = en.projectsCategoryNotListed('Mentoring');
    expect(
      find.text(en.projectsListLine(shown, 'Atelier Lumi', '2026-11-01', '…')),
      findsOneWidget,
    );
    await _openProject(tester);
    expect(
      find.text(en.projectsHeaderLine('Atelier Lumi', shown, '2026-11-01', '…')),
      findsOneWidget,
    );
  });

  testWidgets('a failed read says so, and Try again reads again', (
    tester,
  ) async {
    final door = FakeProjectDoor()..refused.add('list');
    await pumpProjects(tester, _screen, door);

    expect(find.byType(ReadFailureBanner), findsOneWidget);
    expect(find.text(en.projectsUnavailable), findsOneWidget);
    expect(find.text('Website'), findsNothing);

    door.refused.clear();
    await tester.tap(find.byKey(const ValueKey('projects-retry')));
    await settle(tester);
    expect(find.byType(ReadFailureBanner), findsNothing);
    expect(find.text('Website'), findsOneWidget);
  });

  testWidgets('Create draft asks the server; a refusal is said', (
    tester,
  ) async {
    final door = FakeProjectDoor(entries: [entry('t-1', 'Time')]);
    await pumpProjects(tester, _screen, door);
    await _openProject(tester);

    final draft = find.byKey(const ValueKey('project-entry-draft-t-1'));
    expect(find.text(en.projectsCreateDraft), findsOneWidget);
    await tester.tap(draft);
    await settle(tester);
    expect(door.callsOf('bill').single.$2, {'id': 't-1', 'project': 'p-1'});
    expect(door.callsOf('list'), hasLength(2), reason: 'read again after it');

    door.refused.add('bill');
    await tester.tap(draft);
    await settle(tester);
    expect(find.text(en.projectsChangeRefused), findsOneWidget);
  });

  testWidgets('an entry with a supplier makes both drafts', (tester) async {
    final door = FakeProjectDoor(
      entries: [entry('t-1', 'Time', supplier: 's-1')],
    );
    await pumpProjects(tester, _screen, door);
    await _openProject(tester);
    expect(find.text(en.projectsCreateBothDrafts), findsOneWidget);
  });

  testWidgets('Remove asks first, then removes; a refusal is said', (
    tester,
  ) async {
    final door = FakeProjectDoor(entries: [entry('t-1', 'Time')]);
    await pumpProjects(tester, _screen, door);
    await _openProject(tester);

    final remove = find.byKey(const ValueKey('project-entry-remove-t-1'));
    await tester.tap(remove);
    await settle(tester);
    expect(find.text(en.projectsRemoveEntryTitle), findsOneWidget);
    expect(door.callsOf('remove'), isEmpty, reason: 'nothing before the yes');
    await tester.tap(find.byKey(const ValueKey('project-remove-confirm')));
    await settle(tester);
    expect(door.callsOf('remove').single.$2['id'], 't-1');

    door.refused.add('remove');
    await tester.tap(remove);
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('project-remove-confirm')));
    await settle(tester);
    expect(find.text(en.projectsChangeRefused), findsOneWidget);
  });

  testWidgets('a billed entry opens its issued invoice and its supplier '
      'bill; a draft that cannot be read is said', (tester) async {
    final door = FakeProjectDoor(
      entries: [
        entry('t-1', 'Time', supplier: 's-1', invoice: 'd-1', bill: 'b-1'),
      ],
    )..answers['draft'] = {'issued': 'inv-1'};
    await pumpProjects(tester, _screen, door);
    await _openProject(tester);
    expect(
      find.byKey(const ValueKey('project-entry-remove-t-1')),
      findsNothing,
    );

    door.refused.add('draft');
    await tester.tap(find.byKey(const ValueKey('project-entry-invoice-t-1')));
    await settle(tester);
    expect(find.text(en.projectsDraftUnavailable), findsOneWidget);

    door.refused.clear();
    await tester.tap(find.byKey(const ValueKey('project-entry-invoice-t-1')));
    await settle(tester);
    expect(find.text('invoice-inv-1'), findsOneWidget);
  });

  testWidgets('Review supplier bill opens the bill', (tester) async {
    final door = FakeProjectDoor(
      entries: [entry('t-1', 'Time', supplier: 's-1', bill: 'b-1')],
    );
    await pumpProjects(tester, _screen, door);
    await _openProject(tester);
    await tester.tap(find.byKey(const ValueKey('project-entry-bill-t-1')));
    await settle(tester);
    expect(find.text('bill-b-1'), findsOneWidget);
  });

  testWidgets('the projects button names the day\'s scheduled entries and '
      'opens the projects', (tester) async {
    final door = FakeProjectDoor(
      entries: [
        entry('e-1', 'Event', label: 'Kickoff', atTime: '2026-12-12T09:00:00Z'),
      ],
    );
    await pumpProjects(
      tester,
      Scaffold(body: ProjectButton(day: DateTime(2026, 12, 12))),
      door,
    );
    expect(find.textContaining('Kickoff'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('projects-button')));
    await settle(tester);
    expect(find.byType(ProjectsScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('project-event-e-1')), findsOneWidget);
  });

  testWidgets('without the right to issue invoices there is no button', (
    tester,
  ) async {
    await pumpProjects(
      tester,
      const Scaffold(body: ProjectButton()),
      FakeProjectDoor(),
      permissions: const {WorkspacePermission.viewFinances},
    );
    expect(find.byKey(const ValueKey('projects-button')), findsNothing);
  });
}
