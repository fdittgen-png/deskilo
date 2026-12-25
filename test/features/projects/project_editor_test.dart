// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The projects editor files what was typed, as the server takes it: a new
// project with its customer and limits (then open), an entry on the open
// project, and a scheduled event turned into time under the event's id. A
// field that breaks a rule says so under itself and nothing is sent; a
// refusal of the server keeps the sheet open with what was typed. The category
// is picked from the business's service categories; a failed read says so
// through the shared failure view, and Try again reads them again.
import 'dart:async';

import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/service_category.dart';
import 'package:deskilo/features/money/providers/service_category_providers.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

/// The business's clock on [day], mid-morning.
Clock _on(int day) => FixedClock(DateTime.utc(2026, 12, day, 10));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await settle(tester);
}

Future<void> _type(WidgetTester tester, String field, String text) =>
    tester.enterText(
      find.descendant(
        of: find.byKey(ValueKey('project-field-$field')),
        matching: find.byType(TextField),
      ),
      text,
    );

/// The text [field] shows.
String _text(WidgetTester tester, String field) => tester
    .widget<TextField>(
      find.descendant(of: find.byKey(ValueKey('project-field-$field')), matching: find.byType(TextField)),
    )
    .controller!
    .text;

/// Unfolds the fields that are rarely needed.
Future<void> _more(WidgetTester tester) async {
  await tester.tap(find.text('More'));
  await settle(tester);
}

Future<void> _pick(WidgetTester tester, String field, String choice) async {
  await _tap(tester, 'project-field-$field');
  await tester.tap(find.text(choice).last);
  await settle(tester);
}

void main() {
  testWidgets('a new project is checked, filed and opened; a refusal keeps '
      'the sheet open', (tester) async {
    final door = FakeProjectDoor(projects: []);
    await pumpProjects(tester, door);
    await _tap(tester, 'projects-new');

    await _tap(tester, 'project-editor-save');
    expect(find.text(en.projectsRequired), findsOneWidget);
    expect(find.text(en.projectsChooseCustomer), findsOneWidget);
    expect(door.callsOf('create'), isEmpty);

    await _type(tester, 'label', 'Website');
    await _more(tester);
    await _pick(tester, 'category', 'Design');
    await _pick(tester, 'customer', 'Atelier Lumi');
    await _type(tester, 'budget', '12,5');
    await _type(tester, 'hours', '37,5');

    door.refused.add('create');
    await _tap(tester, 'project-editor-save');
    expect(find.byKey(const ValueKey('form-sheet-error')), findsOneWidget);
    expect(find.text(en.projectsChangeRefused), findsOneWidget);

    door.refused.clear();
    await _tap(tester, 'project-editor-save');
    final filed = door.callsOf('create').last.$2;
    expect(filed['title'], 'Website');
    expect(filed['category_id'], designCategory);
    expect(filed['category'], 'Design');
    expect(filed['customer'], 'c-1');
    expect(filed['budget'], '12.5');
    expect(filed['hours'], 37.5);
    expect(filed['ends'], isNull);
    expect(find.byKey(const ValueKey('project-editor-save')), findsNothing);
  });

  testWidgets('the category picker lists the service categories', (
    tester,
  ) async {
    await pumpProjects(tester, FakeProjectDoor(projects: []));
    await _tap(tester, 'projects-new');
    await _more(tester);
    expect(find.byKey(const ValueKey('read-failure')), findsNothing);
    await _tap(tester, 'project-field-category');
    expect(find.text('Design'), findsWidgets);
    expect(find.text('Review'), findsWidgets);
    await tester.tap(find.text('Review').last);
    await settle(tester);
  });

  testWidgets('a failed read of the service categories shows its failure, '
      'and Try again reads them again', (tester) async {
    final categories = _FailingCategories();
    await pumpProjects(
      tester,
      FakeProjectDoor(projects: []),
      serviceCategories: categories,
    );
    await _tap(tester, 'projects-new');
    await _more(tester);
    expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
    expect(find.text(en.readStateFailed), findsOneWidget);

    categories.failing = false;
    await tester.ensureVisible(
      find.byKey(const ValueKey('service-categories-retry')),
    );
    await _tap(tester, 'service-categories-retry');
    expect(find.byKey(const ValueKey('read-failure')), findsNothing);
    await _tap(tester, 'project-field-category');
    expect(find.text('Review'), findsWidgets);
  });

  testWidgets('a later start keeps the end; an end before it is said under the end and not filed', (tester) async {
    final door = FakeProjectDoor(projects: []);
    await pumpProjects(tester, door, clock: _on(7));
    await _tap(tester, 'projects-new');
    await _type(tester, 'label', 'Audit');
    await _pick(tester, 'customer', 'Atelier Lumi');
    await _type(tester, 'end', '12/20/2026');
    await _type(tester, 'day', '12/10/2026');
    await settle(tester);
    expect(_text(tester, 'end'), '12/20/2026');
    expect(find.text('The end is before the start'), findsNothing);

    await _type(tester, 'day', '12/24/2026');
    await settle(tester);
    expect(_text(tester, 'end'), '12/20/2026');
    expect(find.text('The end is before the start'), findsOneWidget);
    await _tap(tester, 'project-editor-save');
    expect(door.callsOf('create'), isEmpty);

    await _type(tester, 'end', '12/31/2026');
    await _tap(tester, 'project-editor-save');
    final filed = door.callsOf('create').single.$2;
    expect(filed['starts'], '2026-12-24');
    expect(filed['ends'], '2026-12-31');
  });

  testWidgets('a start that cannot be read is refused under its field, not replaced by the one before', (tester) async {
    final door = FakeProjectDoor(projects: []);
    await pumpProjects(tester, door, clock: _on(7));
    await _tap(tester, 'projects-new');
    await _type(tester, 'label', 'Audit');
    await _pick(tester, 'customer', 'Atelier Lumi');
    await _type(tester, 'day', '12/99/2026');
    await _tap(tester, 'project-editor-save');
    expect(find.text(en.dateFieldImpossible), findsOneWidget);
    expect(door.callsOf('create'), isEmpty);
  });

  testWidgets('a length in weeks gives the project its last day', (
    tester,
  ) async {
    final door = FakeProjectDoor(projects: []);
    await pumpProjects(
      tester,
      door,
      clock: _on(7),
    );
    await _tap(tester, 'projects-new');
    await _type(tester, 'label', 'Audit');
    await _pick(tester, 'customer', 'Atelier Lumi');
    await _pick(tester, 'unit', en.projectsUnitWeeks);
    await _type(tester, 'duration', '2');
    await settle(tester);
    expect(_text(tester, 'end'), '12/20/2026');
    await _tap(tester, 'project-editor-save');

    final filed = door.callsOf('create').single.$2;
    expect(filed['starts'], '2026-12-07');
    expect(filed['ends'], '2026-12-20');
    expect(filed['hours'], isNull);
  });

  testWidgets('of the end and the duration the one typed last wins and works out the other', (tester) async {
    final door = FakeProjectDoor(projects: []);
    await pumpProjects(tester, door, clock: _on(7));
    await _tap(tester, 'projects-new');
    await _type(tester, 'label', 'Audit');
    await _pick(tester, 'customer', 'Atelier Lumi');
    await _type(tester, 'duration', '10');
    await settle(tester);
    expect(_text(tester, 'end'), '12/16/2026');
    await _type(tester, 'end', '12/14/2026');
    await settle(tester);
    expect(_text(tester, 'duration'), '8');
    await _type(tester, 'day', '12/14/2026');
    await settle(tester);
    expect((_text(tester, 'end'), _text(tester, 'duration')), ('12/14/2026', '1'));
    await _tap(tester, 'project-editor-save');
    expect(door.callsOf('create').single.$2['ends'], '2026-12-14');
  });

  for (final (size, columns) in const [(Size(390, 844), 1), (Size(768, 1024), 2), (Size(1440, 900), 2)]) {
    testWidgets('the project form has $columns column(s) at ${size.width.round()} px, in the order it is thought of', (
      tester,
    ) async {
      await pumpProjects(tester, FakeProjectDoor(projects: []), size: size);
      await _tap(tester, 'projects-new');
      Offset at(String field) => tester.getTopLeft(find.byKey(ValueKey('project-field-$field')));
      const order = ['label', 'customer', 'day', 'end', 'duration', 'hours', 'budget'];
      for (final (before, after) in [for (var i = 1; i < order.length; i++) (order[i - 1], order[i])]) {
        final (a, b) = (at(before), at(after));
        expect(b.dy > a.dy || b.dy == a.dy && b.dx > a.dx, isTrue, reason: '$after follows $before');
      }
      expect(at('end').dy == at('duration').dy, columns == 2);
      expect(at('hours').dy == at('budget').dy, columns == 2);
      expect(at('unit').dy, at('duration').dy, reason: 'the number and its unit stand on one line');
      if (columns == 1) return;
      final form = find.ancestor(of: find.byKey(const ValueKey('project-field-label')), matching: find.byType(Scrollable));
      expect(tester.state<ScrollableState>(form.first).position.maxScrollExtent, 0, reason: 'nothing is scrolled');
    });
  }

  testWidgets('time on the open project is filed with its price; a wrong '
      'amount is said under its field', (tester) async {
    final door = FakeProjectDoor();
    await pumpProjects(
      tester,
      door,
      clock: _on(12),
    );
    await tester.tap(find.text('Website'));
    await settle(tester);
    await _tap(tester, 'project-add-time');

    await _type(tester, 'label', 'Design');
    await _type(tester, 'minutes', '0');
    await _type(tester, 'sell', '80.123');
    await _tap(tester, 'project-editor-save');
    expect(find.text(en.projectsTimeUnread), findsOneWidget);
    expect(find.text(en.projectsAmount(2)), findsOneWidget);
    expect(door.callsOf('add'), isEmpty);

    await _type(tester, 'minutes', '90 min');
    await _type(tester, 'sell', '80');
    await _tap(tester, 'project-editor-save');
    final filed = door.callsOf('add').single.$2;
    expect(filed['kind'], 'Time');
    expect(filed['project'], 'p-1');
    expect(filed['day'], '2026-12-12');
    expect(filed['minutes'], 90);
    expect(filed['sell'], '80');
    expect(filed['supplier'], isNull);
    expect(filed['at_time'], isNull);
  });

  testWidgets('a time is typed as people write it, shown as it was read and filed as its minutes', (tester) async {
    final door = FakeProjectDoor();
    await pumpProjects(tester, door, at: Routes.moneyProject('p-1', tab: ProjectTab.work), clock: _on(12));
    await _tap(tester, 'project-add-time');
    await _type(tester, 'label', 'Design');
    await _type(tester, 'sell', '80');

    await _type(tester, 'minutes', 'two days');
    await _tap(tester, 'project-editor-save');
    expect(find.text('Write the time like 2 d, 7.5 h, 1:30 or 90 min'), findsOneWidget);
    expect(door.callsOf('add'), isEmpty);

    await _type(tester, 'minutes', '1:30');
    await settle(tester);
    expect(find.text('= 1 h 30 min'), findsOneWidget);

    await _type(tester, 'minutes', '2 d');
    await settle(tester);
    expect(find.text('2 days = 16 h'), findsOneWidget);
    await _tap(tester, 'project-editor-save');
    expect(door.callsOf('add').single.$2['minutes'], 960);
  });

  testWidgets('a freelancer\'s cost before VAT stands beside the price and is filed as one; without a freelancer it is '
      'refused', (tester) async {
    final door = FakeProjectDoor();
    await pumpProjects(tester, door, at: Routes.moneyProject('p-1', tab: ProjectTab.work), clock: _on(12));
    await _tap(tester, 'project-add-time');
    expect(find.text('Cost before VAT / h'), findsOneWidget);
    await _type(tester, 'label', 'Drawing');
    await _type(tester, 'minutes', '2 d');
    await _type(tester, 'sell', '80');
    await _type(tester, 'cost', '52.50');
    await _tap(tester, 'project-editor-save');
    expect(find.text(en.projectsChooseSupplier), findsOneWidget);
    expect(door.callsOf('add'), isEmpty);

    await _pick(tester, 'supplier', 'Studio Nord');
    await _tap(tester, 'project-editor-save');
    final filed = door.callsOf('add').single.$2;
    expect((filed['cost_net'], filed['cost'], filed['minutes']), ('52.50', null, 960));
  });

  testWidgets('the cost starts at what the person asked last, on this project before any other, and what was typed '
      'stays', (tester) async {
    final door = FakeProjectDoor(
      projects: [project(), project(id: 'p-2', title: 'Shop')],
      entries: [
        {...entry('e-9', 'Time', supplier: 's-1'), 'project': 'p-2', 'cost': null, 'cost_net': 45, 'day': '2026-12-20'},
        {...entry('e-1', 'Time', supplier: 's-1'), 'cost': null, 'cost_net': 52.5, 'day': '2026-12-01'},
        {...entry('e-0', 'Time', supplier: 's-1'), 'cost': null, 'cost_net': 40, 'day': '2026-11-02'},
      ],
    );
    await pumpProjects(tester, door, at: Routes.moneyProject('p-1', tab: ProjectTab.work), clock: _on(12));
    await _tap(tester, 'project-add-time');
    await _pick(tester, 'supplier', 'Studio Nord');
    expect(_text(tester, 'cost'), '52.5');
    await _pick(tester, 'supplier', en.projectsOwnWork);
    expect(_text(tester, 'cost'), '');
    await _type(tester, 'cost', '60');
    await _pick(tester, 'supplier', 'Studio Nord');
    expect(_text(tester, 'cost'), '60');
  });

  testWidgets('a purchase needs its supplier and the supplier\'s price', (
    tester,
  ) async {
    final door = FakeProjectDoor();
    await pumpProjects(
      tester,
      door,
      clock: _on(12),
    );
    await tester.tap(find.text('Website'));
    await settle(tester);
    await openPart(tester, en.projectsTabWork);
    await _tap(tester, 'project-add-purchase');

    await _type(tester, 'label', 'Fonts');
    await _tap(tester, 'project-editor-save');
    expect(find.text(en.projectsChooseSupplier), findsOneWidget);

    await _pick(tester, 'supplier', 'Studio Nord');
    await _type(tester, 'cost', '30');
    await _tap(tester, 'project-editor-save');
    final filed = door.callsOf('add').single.$2;
    expect(filed['kind'], 'Purchase');
    expect(filed['supplier'], 's-1');
    expect((filed['cost_net'], filed['cost']), ('30', null));
    expect(filed['minutes'], 1);
  });

  testWidgets('a scheduled event needs a project, and a start time where the server knows no event without one', (
    tester,
  ) async {
    final door = FakeProjectDoor(entries: [entry('e-1', 'Time')]);
    await pumpProjects(tester, door);
    await _tap(tester, 'projects-schedule-event');

    await _type(tester, 'label', 'Kickoff');
    await _type(tester, 'minutes', '30 min');
    await _tap(tester, 'project-editor-save');
    expect(find.text(en.projectsChooseProject), findsOneWidget);
    expect(find.byKey(const ValueKey('project-time-problem')), findsOneWidget);
    expect(door.callsOf('add'), isEmpty);
  });

  testWidgets('Log as billable time turns the event into time under its id', (
    tester,
  ) async {
    final door = FakeProjectDoor(
      entries: [
        entry(
          'e-1',
          'Event',
          label: 'Kickoff',
          minutes: 30,
          sell: null,
          atTime: '2026-12-12T09:00:00Z',
        ),
      ],
    );
    await pumpProjects(tester, door);
    await tester.tap(find.text('Website'));
    await settle(tester);
    await openPart(tester, en.projectsTabWork);
    await _tap(tester, 'project-entry-log-e-1');

    await _type(tester, 'sell', '60');
    await _tap(tester, 'project-editor-save');
    final filed = door.callsOf('convert').single.$2;
    expect(filed['id'], 'e-1');
    expect(filed['kind'], 'Time');
    expect(filed['label'], 'Kickoff');
    expect(filed['minutes'], 30);
    expect(filed['day'], '2026-12-12');
    expect(filed['at_time'], isNotNull);
    expect(door.callsOf('add'), isEmpty);
  });

  testWidgets('a project needs a title and a customer only; without a category it is filed with none', (tester) async {
    final door = FakeProjectDoor(projects: []);
    await pumpProjects(tester, door);
    await _tap(tester, 'projects-new');
    await _type(tester, 'label', 'House extension');
    await _pick(tester, 'customer', 'Atelier Lumi');
    await _tap(tester, 'project-editor-save');
    final filed = door.callsOf('create').single.$2;
    expect((filed['category'], filed['category_id']), (null, null));
  });

  testWidgets('with the service categories switched off no category is asked', (tester) async {
    await pumpProjects(
      tester,
      FakeProjectDoor(projects: []),
      features: const {WorkspaceFeature.standaloneInvoicing},
    );
    await _tap(tester, 'projects-new');
    expect(find.byKey(const ValueKey('project-editor-save')), findsOneWidget);
    expect(find.byKey(const ValueKey('project-field-category')), findsNothing);
    expect(find.text('More'), findsNothing);
  });

  testWidgets('New category makes one from the project form and picks it', (tester) async {
    final door = FakeProjectDoor(projects: []);
    await pumpProjects(
      tester,
      door,
      permissions: const {WorkspacePermission.issueInvoices, WorkspacePermission.workspaceSettings},
    );
    await _tap(tester, 'projects-new');
    await _type(tester, 'label', 'House extension');
    await _pick(tester, 'customer', 'Atelier Lumi');
    await _more(tester);
    await _pick(tester, 'category', 'New category');
    await tester.enterText(
      find.descendant(of: find.byKey(const ValueKey('service-category-name')), matching: find.byType(TextField)),
      'Building',
    );
    await _tap(tester, 'service-category-save');
    await _tap(tester, 'project-editor-save');
    expect(door.callsOf('create').single.$2['category'], 'Building');
  });

  testWidgets('suppliers that answer after the form is open fill its list; what was typed stays', (tester) async {
    final late = Completer<List<Supplier>>();
    final door = FakeProjectDoor();
    await pumpProjects(tester, door, at: Routes.moneyProject('p-1', tab: ProjectTab.work), suppliers: () => late.future);
    await _tap(tester, 'project-add-purchase');
    await _type(tester, 'label', 'Timber');
    expect(find.text('Loading suppliers…'), findsOneWidget);
    late.complete([supplier]);
    await settle(tester);
    expect(find.text('Loading suppliers…'), findsNothing);
    await _pick(tester, 'supplier', 'Studio Nord');
    await _type(tester, 'cost', '52.50');
    await _tap(tester, 'project-editor-save');
    final filed = door.callsOf('add').single.$2;
    expect((filed['label'], filed['supplier']), ('Timber', 's-1'));
  });

  testWidgets('suppliers that could not be read are said in the form, and Try again reads them', (tester) async {
    var fails = true;
    await pumpProjects(
      tester,
      FakeProjectDoor(),
      at: Routes.moneyProject('p-1', tab: ProjectTab.work),
      suppliers: () async => fails ? throw StateError('suppliers unread') : [supplier],
    );
    await _tap(tester, 'project-add-purchase');
    await _type(tester, 'label', 'Timber');
    expect(find.byKey(const ValueKey('project-suppliers-retry')), findsOneWidget);
    fails = false;
    await _tap(tester, 'project-suppliers-retry');
    expect(find.byKey(const ValueKey('project-suppliers-retry')), findsNothing);
    expect(find.text('Timber'), findsOneWidget);
    await _pick(tester, 'supplier', 'Studio Nord');
  });

  testWidgets('New customer and New supplier stand in their lists for whoever may add one', (tester) async {
    await pumpProjects(
      tester,
      FakeProjectDoor(),
      at: Routes.moneyProject('p-1', tab: ProjectTab.work),
      permissions: const {WorkspacePermission.issueInvoices, WorkspacePermission.managePurchases},
    );
    await _tap(tester, 'project-add-purchase');
    await _pick(tester, 'supplier', 'New supplier');
    expect(find.byKey(const ValueKey('supplier-tax-id')), findsOneWidget);
  });

  testWidgets('edit right after a save starts from the saved date', (tester) async {
    final door = _KeepingDoor();
    await pumpProjects(tester, door, at: Routes.moneyProject('p-1'));
    await _tap(tester, 'project-edit');
    await _type(tester, 'end', '01/30/2027');

    // the book that follows the save is slow
    door.held = Completer<void>();
    await tester.tap(find.byKey(const ValueKey('project-editor-save')));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(door.callsOf('update').single.$2['ends'], '2027-01-30');
    expect(find.byKey(const ValueKey('project-editor-save')), findsNothing, reason: 'the form does not wait for ever');
    expect(find.byType(LinearProgressIndicator), findsWidgets);

    // an editor opened now would start from the old date: it does not open
    await tester.tap(find.byKey(const ValueKey('project-edit')), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('project-editor-save')), findsNothing);

    door.held!.complete();
    await settle(tester);
    await _tap(tester, 'project-edit');
    expect(_text(tester, 'end'), '1/30/2027');
  });

  testWidgets('a saved field leaves the others as they stand on the server now', (tester) async {
    final door = _KeepingDoor();
    await pumpProjects(tester, door, at: Routes.moneyProject('p-1'));
    await _tap(tester, 'project-edit');
    // somebody else plans more hours while the form is open
    door.projects.single['hours'] = 25;
    await _type(tester, 'label', 'Website relaunch');
    await _tap(tester, 'project-editor-save');

    final filed = door.callsOf('update').single.$2;
    expect(filed['title'], 'Website relaunch');
    expect(filed['hours'], 25);
  });
}

/// A door that keeps a filed change, as the server does. While [held] is open, a list asked for after a change waits.
class _KeepingDoor extends FakeProjectDoor {
  Completer<void>? held;

  @override
  Future<ProjectRow> call(String w, String op, ProjectRow data) async {
    final answer = await super.call(w, op, data);
    // the amount comes typed and is kept as a number
    if (op == 'update') projects.single.addAll({...data, 'budget': num.tryParse('${data['budget']}')});
    if (op == 'list' && callsOf('update').isNotEmpty) await held?.future;
    return op == 'list' ? {...answer, 'projects': [for (final p in projects) {...p}]} : answer;
  }
}

/// Service categories whose read fails until [failing] is cleared.
class _FailingCategories extends InMemoryServiceCategories {
  _FailingCategories() : super.starter(ws, const ['Design', 'Review']);

  bool failing = true;

  @override
  Future<List<ServiceCategory>> categories(String workspaceId) async =>
      failing ? throw StateError('categories unread') : super.categories(workspaceId);
}
