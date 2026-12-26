// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The team on the project's page and who does its work, on a phone and at the desk: the order of the people, the order
// to a supplier, that an event is done, open again and given to somebody, that somebody else was faster, and what the
// page leaves out for one person alone, over an older server and while names could not be read.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/presentation/project_assign.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

/// Tall, so that a whole part is built at once.
const _sizes = {'phone': Size(390, 2600), 'desk': Size(1440, 2600)};
const _names = {'m-1': 'Mia', 'm-2': 'Noah', 'm-4': 'Lea'};

/// An active member of the business; Mia (m-1) is the person who uses the app.
Member _member(String id) =>
    Member(id: id, workspaceId: ws, userId: 'u-$id', isAdmin: false, isOwner: false, status: MemberStatus.active);
final _three = [_member('m-1'), _member('m-2'), _member('m-4')];

/// An entry as today's server sends it: who does it and whether it was done stand on it, also when nobody does.
ProjectRow _known(String id, String kind, {String label = 'Review', String? worker, String? supplier, String? done}) =>
    {
      ...entry(id, kind, label: label, supplier: supplier, sell: kind == 'Event' || kind == 'Partner' ? null : 80),
      'worker': worker,
      'done_on': done,
    };

/// A door on one project, led by Mia, with [entries].
FakeProjectDoor _door(List<ProjectRow> entries) => FakeProjectDoor(
  projects: [
    {...project(), 'lead': 'm-1', 'supply': 'general', 'vat_rate_id': null, 'cost_budget': null, 'revision': 1},
  ],
  entries: entries,
);

/// Opens the part [at] of the project over [door] on a window of [size]; [members] and [names] answer each read of them.
Future<void> _pump(
  WidgetTester tester,
  FakeProjectDoor door, {
  ProjectTab at = ProjectTab.work,
  String size = 'phone',
  List<Member> Function()? members,
  Map<String, String> Function()? names,
  ({Set<WorkspaceFeature> features, Set<WorkspacePermission> rights})? may,
}) => pumpProjects(
  tester,
  door,
  at: Routes.moneyProject('p-1', tab: at),
  size: _sizes[size]!,
  clock: FixedClock(DateTime.utc(2026, 12, 12, 10)),
  features: may?.features ?? const {WorkspaceFeature.standaloneInvoicing},
  permissions: may?.rights ?? const {WorkspacePermission.issueInvoices},
  suppliers: () async => const [supplier, Supplier(id: 's-2', number: '2', name: 'Studio Nord')],
  more: [
    myMemberProvider.overrideWith((ref) async => _member('m-1')),
    workspaceMembersProvider.overrideWith((ref) async => members?.call() ?? _three),
    memberNamesProvider.overrideWith((ref) async => names?.call() ?? _names),
  ],
);

Finder _key(String key) => find.byKey(ValueKey(key));

/// Presses the control with [key].
Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.tap(_key(key));
  await settle(tester);
}

/// What the card of the entry [id] says: its title and its line.
List<String> _card(WidgetTester tester, String id) => [
  for (final t in tester.widgetList<Text>(
    find.descendant(
      of: find.descendant(of: _key('project-entry-$id'), matching: find.byType(ListTile)),
      matching: find.byType(Text),
    ),
  ))
    t.data!,
];

/// The titles and roles of the people, from the top.
List<String> _people(WidgetTester tester) => [
  for (final tile in tester.widgetList<ListTile>(
    find.descendant(of: find.byType(Card), matching: find.byType(ListTile)),
  ))
    '${(tile.title! as Text).data} / ${(tile.subtitle! as Text).data}',
];

/// The list of who does it, as the form draws it.
AppDropdownField<ProjectDoer> _list(WidgetTester tester) => tester.widget(find.byType(AppDropdownField<ProjectDoer>));

/// Chooses [name] in the list of who does it.
Future<void> _pick(WidgetTester tester, String name) async {
  await _press(tester, 'project-field-worker');
  await tester.tap(find.text(name).last);
  await settle(tester);
}

/// A refusal naming [field] for [reason].
Refusal _refused(String field, String reason) =>
    Refusal(code: DkCode.dkg11, message: 'refused', details: jsonEncode({'field': field, 'reason': reason}));

/// Somebody else does the event by now.
final _changed = Refusal(code: DkCode.dk409, message: 'changed', details: jsonEncode({'reason': 'event_changed'}));
const _gone = Refusal(code: PgCode.noDataFound, message: 'unknown entry');

void main() {
  const buys = (
    features: {WorkspaceFeature.purchases, WorkspaceFeature.purchaseOrders},
    rights: {WorkspacePermission.managePurchases},
  );

  for (final size in _sizes.keys) {
    testWidgets('on a $size the team is the customer, the lead, the members and the suppliers, each with the role', (
      tester,
    ) async {
      final door = _door([
        _known('s-a', 'Partner', label: 'Print', supplier: 's-2'),
        _known('m-a', 'Partner', label: 'Design', worker: 'm-2'),
        _known('s-b', 'Partner', label: 'Photos', supplier: 's-1'),
        _known('m-b', 'Partner', label: 'Text', worker: 'm-4'),
      ]);
      await _pump(tester, door, at: ProjectTab.team, size: size);
      expect(_people(tester), [
        'Atelier Lumi / ${en.invoicingColCustomer}',
        'Mia / ${en.projectsFieldLead}',
        'Noah / Design',
        'Lea / Text',
        'Studio Nord / Print',
        'Studio Nord / Photos',
      ]);
      expect(find.text(en.stockEmptyOrder), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('on a $size an event says who does it; Done, Reopen and Assign are filed and read again', (
      tester,
    ) async {
      final door = _door([
        _known('e-1', 'Event', worker: 'm-2'),
        _known('e-2', 'Event', done: '2026-12-11'),
        _known('t-1', 'Time', worker: 'm-4'),
        _known('t-2', 'Time', supplier: 's-1'),
        _known('e-3', 'Event'),
      ]);
      await _pump(tester, door, size: size);
      expect(_card(tester, 'e-1').last, endsWith(' · Noah'));
      expect(_card(tester, 'e-2').last, endsWith('· done on Dec 11, 2026'));
      expect(_card(tester, 'e-2').last, isNot(contains(en.projectsNobodyYet)));
      expect(_card(tester, 'e-3').last, endsWith(' · nobody yet'));
      expect(_card(tester, 't-1').last, endsWith(' · Lea'));
      expect(_card(tester, 't-2').last, isNot(contains(en.projectsNobodyYet)));
      for (final id in ['e-1', 'e-2', 'e-3']) {
        expect(_key('project-entry-log-$id'), findsOneWidget, reason: 'time is logged from every event');
      }
      expect(_key('project-entry-assign-e-2'), findsNothing);
      expect(_key('project-entry-done-t-1'), findsNothing);

      var reads = door.callsOf('entries').length;
      door.entries[0]['done_on'] = '2026-12-12';
      await _press(tester, 'project-entry-done-e-1');
      expect(door.callsOf('done').single.$2, containsPair('id', 'e-1'));
      expect(door.callsOf('entries').length, greaterThan(reads));
      expect(_card(tester, 'e-1').last, endsWith(' · Noah · done on Dec 12, 2026'));

      door.entries[1]['done_on'] = null;
      await _press(tester, 'project-entry-reopen-e-2');
      expect(door.callsOf('reopen').single.$2, containsPair('id', 'e-2'));
      expect(_key('project-entry-done-e-2'), findsOneWidget);

      reads = door.callsOf('entries').length;
      await _press(tester, 'project-entry-assign-e-3');
      expect(find.text('Who does Review?'), findsOneWidget);
      expect(_list(tester).value, (member: null));
      await _pick(tester, 'Lea');
      door.entries[4]['worker'] = 'm-4';
      await _press(tester, 'project-assign-save');
      final sent = door.callsOf('assign').single.$2;
      expect((sent['id'], sent['worker'], sent['expected_worker']), ('e-3', 'm-4', null));
      expect(_key('project-assign-save'), findsNothing);
      expect(door.callsOf('entries').length, greaterThan(reads));
      expect(_card(tester, 'e-3').last, endsWith(' · Lea'));
    });
  }

  testWidgets('who may order orders from the supplier on the card, told apart by id', (tester) async {
    final door = _door([
      _known('s-a', 'Partner', label: 'Print', supplier: 's-1'),
      _known('s-b', 'Partner', label: 'Photos', supplier: 's-2'),
      _known('m-a', 'Partner', worker: 'm-2'),
    ]);
    await _pump(tester, door, at: ProjectTab.team, may: buys);
    expect(_key('project-entry-order-m-a'), findsNothing);
    expect(_key('project-entry-order-s-a'), findsOneWidget);
    await _press(tester, 'project-entry-order-s-b');
    expect(find.textContaining('s-2'), findsOneWidget);
    expect(find.textContaining('order-'), findsOneWidget);
  });

  for (final (what, features, rights) in [
    ('the right', buys.features, const {WorkspacePermission.issueInvoices}),
    ('the purchases', const {WorkspaceFeature.purchaseOrders}, buys.rights),
    ('the purchase orders', const {WorkspaceFeature.purchases}, buys.rights),
  ]) {
    testWidgets('without $what there is no way to order', (tester) async {
      final door = _door([_known('s-a', 'Partner', supplier: 's-1')]);
      await _pump(tester, door, at: ProjectTab.team, may: (features: features, rights: rights));
      expect(find.text('Studio Nord'), findsOneWidget);
      expect(find.text(en.stockEmptyOrder), findsNothing);
    });
  }

  testWidgets('somebody was faster: the form shows who stands there now, and the next Save is made on that', (
    tester,
  ) async {
    final door = _door([_known('e-1', 'Event', worker: 'm-2')]);
    await _pump(tester, door);
    await _press(tester, 'project-entry-assign-e-1');
    await _pick(tester, 'Mia');
    door.failures['assign'] = _changed;
    door.entries[0]['worker'] = 'm-4';
    await _press(tester, 'project-assign-save');
    expect(find.text(en.projectsWorkerChanged('Lea')), findsOneWidget);
    expect(_list(tester).value, (member: 'm-4'));

    door.failures.clear();
    await _pick(tester, 'Mia');
    await _press(tester, 'project-assign-save');
    final sent = door.callsOf('assign').last.$2;
    expect((sent['worker'], sent['expected_worker']), ('m-1', 'm-4'));
    expect(_key('project-assign-save'), findsNothing);
  });

  testWidgets('somebody was faster and the event cannot be read again: that is said, and Save tries once more', (
    tester,
  ) async {
    final door = _door([_known('e-1', 'Event', worker: 'm-2')]);
    await _pump(tester, door);
    await _press(tester, 'project-entry-assign-e-1');
    await _pick(tester, 'Mia');
    door.failures.addAll({'assign': _changed, 'list': Exception('SocketException: no route')});
    door.entries[0]['worker'] = 'm-4';
    await _press(tester, 'project-assign-save');
    expect(_key('form-sheet-error'), findsOneWidget);
    door.failures.remove('list');
    await _press(tester, 'project-assign-save');
    expect(find.text(en.projectsWorkerChanged('Lea')), findsOneWidget);
  });

  final overtaken = <String, (Refusal, void Function(FakeProjectDoor), String)>{
    'done': (_refused('id', 'done'), (d) => d.entries[0]['done_on'] = '2026-12-12', en.projectsEventDone),
    'logged as time': (_refused('id', 'not_an_event'), (d) => d.entries[0]['kind'] = 'Time', en.projectsEventLogged),
    'taken out': (_gone, (d) => d.entries.clear(), en.projectsEventGone),
  };
  for (final MapEntry(key: what, value: (refusal, change, words)) in overtaken.entries) {
    testWidgets('$what meanwhile is said in the task, and there is nothing to save any more', (tester) async {
      final door = _door([_known('e-1', 'Event', worker: 'm-2')]);
      await _pump(tester, door);
      await _press(tester, 'project-entry-assign-e-1');
      await _pick(tester, 'Mia');
      door.failures['assign'] = refusal;
      change(door);
      await _press(tester, 'project-assign-save');
      expect(find.text(words), findsOneWidget);
      expect(_key('project-assign-save'), findsNothing);
      expect(_key('project-field-worker'), findsNothing);
    });
  }

  testWidgets('who has left meanwhile is said at the field and not offered again', (tester) async {
    var members = _three;
    final door = _door([_known('e-1', 'Event', worker: 'm-1')]);
    await _pump(tester, door, members: () => members);
    await _press(tester, 'project-entry-assign-e-1');
    await _pick(tester, 'Noah');
    door.failures['assign'] = _refused('worker', 'unknown');
    members = [_member('m-1'), _member('m-4')];
    await _press(tester, 'project-assign-save');
    expect(find.text(en.projectsWorkerGone), findsOneWidget);
    expect([for (final (_, name) in _list(tester).items) name], ['Mia', 'Lea', en.visibilityNobody]);
    door.failures.clear();
    await _press(tester, 'project-assign-save');
    expect(find.text(en.projectsChooseMember), findsWidgets);
    expect(door.callsOf('assign'), hasLength(1));
    await _pick(tester, 'Lea');
    await _press(tester, 'project-assign-save');
    expect(door.callsOf('assign').last.$2['worker'], 'm-4');
  });

  testWidgets('a form left open over another business than the one shown saves nothing and says so', (tester) async {
    final door = _door([_known('e-1', 'Event', worker: 'm-2')]);
    await _pump(tester, door);
    const event = ProjectEntry(
      id: 'e-1',
      project: 'p-1',
      kind: ProjectKind.event,
      label: 'Review',
      day: '2026-12-12',
      minutes: 60,
      doer: (member: 'm-2'),
    );
    unawaited(
      openProjectAssign(
        tester.element(_key('project-tabs')),
        workspaceId: 'ws-2',
        book: const ProjectBook(projects: [], entries: [event]),
        event: event,
      ),
    );
    await settle(tester);
    await _press(tester, 'project-assign-save');
    expect(find.text(en.projectsChangeRefused), findsOneWidget);
    expect(door.callsOf('assign'), isEmpty);
  });

  testWidgets('Done on an event somebody took out says so, and the page is read again', (tester) async {
    final door = _door([_known('e-1', 'Event', worker: 'm-2')]);
    await _pump(tester, door);
    door.failures['done'] = _gone;
    door.entries.clear();
    await _press(tester, 'project-entry-done-e-1');
    expect(find.text(en.projectsEventGone), findsOneWidget);
    expect(_key('project-entry-e-1'), findsNothing);
  });

  testWidgets('one person alone is not named and sees no Assign on their own event, but on one nobody does', (
    tester,
  ) async {
    final door = _door([_known('e-1', 'Event', worker: 'm-1'), _known('e-2', 'Event')]);
    await _pump(tester, door, members: () => [_member('m-1')]);
    expect(_card(tester, 'e-1').last, isNot(contains('Mia')));
    expect(_card(tester, 'e-2').last, isNot(contains(en.projectsNobodyYet)));
    expect(_key('project-entry-assign-e-1'), findsNothing);
    expect(_key('project-entry-done-e-1'), findsOneWidget);
    await _press(tester, 'project-entry-assign-e-2');
    await _pick(tester, 'Mia');
    await _press(tester, 'project-assign-save');
    expect(door.callsOf('assign').single.$2['worker'], 'm-1');
  });

  testWidgets('over a server that does not say who does what the page is as it was', (tester) async {
    final door = _door([entry('e-1', 'Event', sell: null), entry('t-1', 'Time')]);
    await _pump(tester, door);
    for (final act in ['done', 'reopen', 'assign']) {
      expect(_key('project-entry-$act-e-1'), findsNothing);
    }
    expect(_key('project-entry-log-e-1'), findsOneWidget);
    expect(find.textContaining(en.projectsNobodyYet), findsNothing);
  });

  testWidgets('names that could not be read: the card keeps its kind, the page says so and Try again reads them', (
    tester,
  ) async {
    var reads = 0;
    final door = _door([_known('m-a', 'Partner', label: 'Design', worker: 'm-2')]);
    await _pump(tester, door, at: ProjectTab.team, names: () => reads++ == 0 ? throw Exception('no names') : _names);
    expect(_card(tester, 'm-a'), [en.refFacetPerson, 'Design']);
    expect(find.text(en.projectsContactsPartial), findsOneWidget);
    await _press(tester, 'project-names-retry');
    expect(_card(tester, 'm-a'), ['Noah', 'Design']);
    expect(find.text(en.projectsContactsPartial), findsNothing);
  });

  testWidgets('members that could not be read are said too, and Try again names who does the work', (tester) async {
    var reads = 0;
    final door = _door([_known('e-1', 'Event', worker: 'm-2')]);
    await _pump(tester, door, members: () => reads++ == 0 ? throw Exception('no members') : _three);
    expect(find.text(en.projectsContactsPartial), findsOneWidget);
    await _press(tester, 'project-names-retry');
    expect(_card(tester, 'e-1').last, endsWith(' · Noah'));
    expect(find.text(en.projectsContactsPartial), findsNothing);
  });
}
