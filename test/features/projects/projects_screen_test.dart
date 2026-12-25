// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The projects in Sales as a person who issues invoices uses them: the table
// and an open project read from the projects door (beside the table on a large
// window, a page of its own below it), a failed read said with Try again
// (never shown as no projects), and each action on an entry — make its drafts,
// remove it, open its invoice or bill — the server's decision, a refusal said
// instead of shown as done. A category kept from before that names no service
// category is marked so.
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/ui/async_read_body.dart';
import 'package:deskilo/features/projects/presentation/project_record_screen.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

Future<void> _openProject(WidgetTester tester) async {
  await tester.tap(find.text('Website'));
  await settle(tester);
}

/// The card of the entry [id].
Finder _card(String id) => find.byKey(ValueKey('project-entry-$id'));

void main() {
  testWidgets('the table reads the projects; an open one shows its figures '
      'and entries, and Back returns to the table', (tester) async {
    final door = FakeProjectDoor(
      entries: [entry('t-1', 'Time'), entry('s-1', 'Sale', sell: 50)],
    );
    await pumpProjects(tester, door);

    expect(find.text('Projects'), findsOneWidget, reason: 'the name of the menu, without the currency');
    expect(find.text('Website'), findsOneWidget);
    expect(find.text('Atelier Lumi'), findsOneWidget);
    expect(find.text('Design'), findsOneWidget);
    expect(find.text('Nov 1, 2026, open end'), findsOneWidget);

    await _openProject(tester);
    expect(find.text('Time: 1 h 30 min of 10 h'), findsOneWidget);
    expect(find.text('Sales before VAT: €170.00 of €1,000.00'), findsOneWidget);
    expect(find.text(en.projectsEntryTitle('Time', 'Design')), findsOneWidget);
    expect(
      find.text(en.projectsAddKind(en.refFacetPerson)),
      findsOneWidget,
    );

    await tester.tap(find.byType(BackButton));
    await settle(tester);
    expect(find.byType(ProjectRecordScreen), findsNothing);
    expect(find.text('Website'), findsOneWidget);
  });

  testWidgets('a project offers a time, a sale, a purchase, a person and an event; the event is on this project', (
    tester,
  ) async {
    final door = FakeProjectDoor(projects: [project(), project(id: 'p-2', title: 'Shop')]);
    await pumpProjects(tester, door, at: '/money/projects/p-1');
    for (final chip in ['+ Time', '+ Sale', '+ Purchase', '+ Person', '+ Event']) {
      expect(find.text(chip), findsOneWidget);
    }
    await tester.tap(find.text('+ Event'));
    await settle(tester);
    expect(
      find.descendant(of: find.byKey(const ValueKey('project-field-project')), matching: find.text('Website')),
      findsOneWidget,
    );
  });

  for (final size in const [Size(390, 844), Size(768, 1024), Size(1440, 900)]) {
    testWidgets('a new event is offered in words at ${size.width.round()} px', (tester) async {
      await pumpProjects(tester, FakeProjectDoor(), size: size);
      expect(find.text('New event').hitTestable(), findsOneWidget);
      await tester.tap(find.text('New event'));
      await settle(tester);
      expect(find.byKey(const ValueKey('project-field-project')), findsOneWidget);
    });
  }

  testWidgets('an entry says its time in hours; a sale has none', (tester) async {
    await pumpProjects(
      tester,
      FakeProjectDoor(entries: [entry('t-1', 'Time', minutes: 960), entry('s-1', 'Sale', minutes: 1, sell: 50)]),
      at: '/money/projects/p-1',
    );
    expect(find.descendant(of: _card('t-1'), matching: find.textContaining('16 h')), findsOneWidget);
    expect(find.descendant(of: _card('s-1'), matching: find.textContaining(RegExp(r'\b1 min|\bh\b'))), findsNothing);
  });

  testWidgets('an entry says how its price and its cost come about; an old cost says it holds the VAT', (tester) async {
    await pumpProjects(
      tester,
      FakeProjectDoor(
        entries: [
          {...entry('t-1', 'Time', minutes: 960, supplier: 's-1'), 'cost': null, 'cost_net': 52.5},
          entry('t-2', 'Time', minutes: 960, supplier: 's-1'),
          {...entry('b-1', 'Purchase', minutes: 1, sell: null, supplier: 's-1'), 'cost': null, 'cost_net': 30},
          {...entry('w-1', 'Partner', label: 'Architect', minutes: 1, sell: null, supplier: 's-1'), 'cost': null},
        ],
      ),
      at: '/money/projects/p-1',
    );
    Finder on(String id, String text) => find.descendant(of: _card(id), matching: find.text(text));
    expect(on('t-1', 'Dec 12, 2026 · 16 h × €80.00 = €1,280.00 · cost €840.00 (Studio Nord)'), findsOneWidget);
    expect(on('t-2', 'Dec 12, 2026 · 16 h × €80.00 = €1,280.00 · cost €640.00 incl. VAT (Studio Nord)'), findsOneWidget);
    expect(on('b-1', 'Dec 12, 2026 · cost €30.00 (Studio Nord)'), findsOneWidget);
    // a person on the team: the name and the role, nothing else
    final said = tester.widgetList<Text>(find.descendant(of: _card('w-1'), matching: find.byType(Text)));
    expect(said.map((t) => t.data), ['Studio Nord', 'Architect']);
  });

  testWidgets('on a phone each project is a card with its line', (tester) async {
    await pumpProjects(tester, FakeProjectDoor(), size: const Size(390, 844));
    expect(
      find.text('Atelier Lumi · Design · Nov 1, 2026, open end'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('project-p-1')));
    await settle(tester);
    expect(find.byType(ProjectRecordScreen), findsOneWidget);
  });

  testWidgets('on a large window the project opens beside the table and '
      'closes back to it', (tester) async {
    await pumpProjects(tester, FakeProjectDoor(), size: const Size(1400, 900));
    await _openProject(tester);
    expect(find.byType(ProjectRecordScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('records-row-p-1')), findsOneWidget, reason: 'the table stays');

    await tester.tap(find.byKey(const ValueKey('record-pane-close')));
    await settle(tester);
    expect(find.byType(ProjectRecordScreen), findsNothing);
  });

  testWidgets('an address naming no project says so', (tester) async {
    await pumpProjects(tester, FakeProjectDoor(), at: '/money/projects/p-9');
    expect(find.byKey(const ValueKey('project-gone')), findsOneWidget);
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('the name of the open project stands once in its panel at ${size.width.round()} px', (tester) async {
      await pumpProjects(tester, FakeProjectDoor(), at: '/money/projects/p-1', size: size);
      expect(
        find.descendant(of: find.byType(ProjectRecordScreen), matching: find.text('Website')),
        findsOneWidget,
      );
    });
  }

  testWidgets('an entry of a kind this app does not know shows its name, its day and its text, and offers nothing', (
    tester,
  ) async {
    final door = FakeProjectDoor(
      entries: [
        entry('x-1', 'Mileage', label: 'Drive to Lyon', sell: 999, atTime: '2026-12-12T09:00:00Z'),
        entry('x-2', 'Mileage', label: 'Drive back', sell: 999, invoice: 'd-1', bill: 'b-1', supplier: 's-1'),
        entry('t-1', 'Time'),
      ],
    );
    await pumpProjects(tester, door, at: '/money/projects/p-1');

    for (final (id, text) in [('x-1', 'Drive to Lyon'), ('x-2', 'Drive back')]) {
      final said = tester.widgetList<Text>(find.descendant(of: _card(id), matching: find.byType(Text)));
      expect(said.map((t) => t.data), ['Mileage · $text', 'Dec 12, 2026']);
      expect(
        find.descendant(of: _card(id), matching: find.bySubtype<ButtonStyleButton>()),
        findsNothing,
      );
      expect(find.descendant(of: _card(id), matching: find.byType(IconButton)), findsNothing);
    }
    // it counts in no total, and the entries beside it keep what they offer
    expect(find.text('Time: 1 h 30 min of 10 h'), findsOneWidget);
    expect(find.text('Sales before VAT: €120.00 of €1,000.00'), findsOneWidget);
    expect(find.byKey(const ValueKey('project-entry-draft-t-1')), findsOneWidget);
  });

  testWidgets('no project yet is said', (tester) async {
    await pumpProjects(tester, FakeProjectDoor(projects: []));
    expect(find.text(en.projectsEmpty), findsOneWidget);
  });

  testWidgets('a category the business has not listed shows its name and nothing else', (tester) async {
    final door = FakeProjectDoor(
      projects: [project(category: 'Mentoring', categoryId: null)],
    );
    await pumpProjects(tester, door);
    expect(find.text('Mentoring'), findsOneWidget);
    await _openProject(tester);
    expect(
      find.text('Atelier Lumi · Mentoring · Nov 1, 2026, open end'),
      findsOneWidget,
    );
  });

  testWidgets('a failed read says so, and Try again reads again', (
    tester,
  ) async {
    final door = FakeProjectDoor()..refused.add('list');
    await pumpProjects(tester, door);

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
    await pumpProjects(tester, door);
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
    await pumpProjects(tester, door);
    await _openProject(tester);
    expect(find.text(en.projectsCreateBothDrafts), findsOneWidget);
  });

  testWidgets('Remove asks first, then removes; a refusal is said', (
    tester,
  ) async {
    final door = FakeProjectDoor(entries: [entry('t-1', 'Time')]);
    await pumpProjects(tester, door);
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
    await pumpProjects(tester, door);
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
    await pumpProjects(tester, door);
    await _openProject(tester);
    await tester.tap(find.byKey(const ValueKey('project-entry-bill-t-1')));
    await settle(tester);
    expect(find.text('bill-b-1'), findsOneWidget);
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('Review supplier bill shows the bill at ${size.width.round()} px', (tester) async {
      final door = FakeProjectDoor(entries: [entry('e-1', 'Purchase', sell: null, supplier: 's-1', bill: 'b-1')]);
      await pumpProjects(tester, door, at: '/money/projects/p-1', size: size);
      await tester.ensureVisible(find.byKey(const ValueKey('project-entry-bill-e-1')));
      await tester.tap(find.byKey(const ValueKey('project-entry-bill-e-1')));
      await settle(tester);
      expect(find.text('bill-b-1'), findsOneWidget);
    });
  }

  for (final plans in [false, true]) {
    testWidgets(
      'an open project ${plans ? 'leads to its schedule' : 'has none where the business does not plan its projects'}',
      (tester) async {
        await pumpProjects(
          tester,
          FakeProjectDoor(),
          at: '${Routes.moneyProjects}/p-1',
          features: {WorkspaceFeature.standaloneInvoicing, if (plans) WorkspaceFeature.projectSchedule},
        );
        final way = find.byKey(const ValueKey('project-schedule'));
        expect(way, plans ? findsOneWidget : findsNothing);
        if (!plans) return;
        await tester.tap(way);
        await settle(tester);
        expect(find.text('schedule-p-1'), findsOneWidget);
      },
    );
  }
}
