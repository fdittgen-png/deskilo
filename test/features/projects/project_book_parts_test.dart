// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The project book is read in parts: the list asks for the projects only, an open project for its own entries, and a change
// of an entry reads the entries again and not the projects. The parts of a long project become one list, whole also when an
// entry moves while they are read.
import 'dart:io';

import 'package:deskilo/core/demo/data/demo_project_parts.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/projects/data/project_repository.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

/// The questions of the book that [door] was asked, in order.
List<String> _reads(FakeProjectDoor door) => [
  for (final (op, _) in door.calls)
    if (demoProjectParts.contains(op) || op == 'list') op,
];

/// The entry [n] of a long project, on a day of its own; every seventh waits for a decision.
ProjectRow _long(int n) => {
  ...entry('e-$n', 'Time', label: 'Work $n'),
  'day': DateTime.utc(2020).add(Duration(days: n)).toIso8601String().substring(0, 10),
  if (n % 7 == 0) 'state': 'awaiting' else 'state': 'ready',
};

/// A project of 2,300 entries, which the server answers in three parts.
FakeProjectDoor _longDoor() => FakeProjectDoor(entries: [for (var n = 0; n < 2300; n++) _long(n)]);

const _open = (workspaceId: 'ws', project: 'p-1');

/// Listens to the book of the open project as [door] answers it.
ProviderContainer _listening(FakeProjectDoor door) {
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [projectCommandProvider.overrideWithValue(door.call)],
  );
  addTearDown(container.dispose);
  container.listen(openProjectBookProvider(_open), (_, _) {});
  return container;
}

void main() {
  testWidgets('the list asks for the projects and for no entry', (tester) async {
    final door = FakeProjectDoor(entries: [entry('t-1', 'Time')]);
    await pumpProjects(tester, door);
    expect(find.text('Website'), findsWidgets);
    expect(_reads(door), ['projects']);
  });

  testWidgets('an open project asks for its own entries, and tries again only what failed', (tester) async {
    final door = FakeProjectDoor(entries: [entry('t-1', 'Time', label: 'Wireframes')])..refused.add('entries');
    await pumpProjects(tester, door, at: Routes.moneyProject('p-1'));
    await openPart(tester, 'Work');
    expect(find.textContaining('Wireframes'), findsNothing);
    final asked = door.callsOf('projects').length;
    door.refused.clear();
    await tester.tap(find.byKey(const ValueKey('projects-retry')).first);
    await settle(tester);
    expect(find.textContaining('Wireframes'), findsWidgets);
    expect(door.callsOf('projects'), hasLength(asked), reason: 'the projects were read');
    expect(door.callsOf('entries').map((c) => c.$2['project']).toSet(), {'p-1'});
    expect(_reads(door).toSet(), {'projects', 'entries'});
  });

  test('three parts become one list, the last day first', () async {
    final door = _longDoor();
    final book = await ProjectRepository(door.call).work('ws', 'p-1');
    expect(door.callsOf('entries').map((c) => c.$2.containsKey('after')), [false, true, true]);
    expect(book.entries.length + book.waiting.length, 2300);
    expect(book.waiting, hasLength(329), reason: 'what waits stands apart, from every part');
    expect((book.entries.first.id, book.entries.last.id), ('e-2299', 'e-1'));
  });

  test('an entry that moves while the parts are read is neither lost nor doubled', () async {
    for (final (from, to) in [(5, '2031-01-01'), (2295, '2019-01-01')]) {
      final door = _longDoor();
      var asked = 0;
      final book = await ProjectRepository((w, op, data) {
        if (++asked == 2) door.entries.firstWhere((e) => e['id'] == 'e-$from')['day'] = to;
        return door.call(w, op, data);
      }).work('ws', 'p-1');
      final ids = [for (final e in book.entries) e.id, for (final t in book.waiting) t.entry.id];
      expect(ids, hasLength(2300));
      expect(ids.toSet(), hasLength(2300));
      expect(book.entries.singleWhere((e) => e.id == 'e-$from').day, to);
    }
  });

  test('entries that never come to rest end the read all the same', () async {
    final door = _longDoor();
    var asked = 0;
    final book = await ProjectRepository((w, op, data) async {
      asked++;
      final answer = await door.call(w, op, data);
      return {...answer, 'total': 1};
    }).work('ws', 'p-1');
    expect((asked, book.entries.length + book.waiting.length), (9, 2300));
  });

  test('a change of an entry reads the entries again and not the projects, and keeps what is shown', () async {
    final door = FakeProjectDoor(entries: [entry('t-1', 'Time')]);
    final container = _listening(door);
    await container.read(projectWorkProvider(_open).future);
    door.entries.add(entry('t-2', 'Time'));
    container.invalidate(projectWorkProvider);
    final meanwhile = container.read(openProjectBookProvider(_open));
    expect((meanwhile.isLoading, meanwhile.value?.entries.length), (true, 1));
    await container.read(projectWorkProvider(_open).future);
    expect(container.read(openProjectBookProvider(_open)).value?.entries, hasLength(2));
    expect(_reads(door), ['projects', 'entries', 'entries']);
  });

  test('a project the business does not have is missing, and no failure', () async {
    final container = _listening(FakeProjectDoor());
    const other = (workspaceId: 'ws', project: 'p-9');
    container.listen(openProjectBookProvider(other), (_, _) {});
    await container.read(projectListProvider('ws').future);
    await pumpEventQueue();
    final read = container.read(openProjectBookProvider(other));
    expect((read.hasError, read.value?.project('p-9')), (false, null));
  });

  test('the last price of a supplier is that of the project, else the last on any', () async {
    final door = FakeProjectDoor(
      projects: [project(), project(id: 'p-2')],
      entries: [
        {...entry('t-1', 'Time', supplier: 'sup-1'), 'cost': null, 'cost_net': 30, 'day': '2026-12-01'},
        {...entry('t-2', 'Time', supplier: 'sup-1'), 'cost': null, 'cost_net': 45, 'project': 'p-2'},
        {...entry('t-3', 'Time', supplier: 'sup-2'), 'cost': null, 'cost_net': 50, 'project': 'p-2'},
      ],
    );
    final book = await ProjectRepository(door.call).work('ws', 'p-1');
    String? last(String supplier, String on) => book.lastHourlyCost(supplier, project: on)?.toString();
    expect((last('sup-1', 'p-1'), last('sup-2', 'p-1'), last('sup-3', 'p-1')), ('30', '50', null));
  });

  test('the dated work is that between two moments, of every project', () async {
    final door = FakeProjectDoor(
      projects: [project(), project(id: 'p-2')],
      entries: [
        entry('t-1', 'Time', atTime: '2026-12-01T00:00:00Z'),
        {...entry('t-2', 'Time', atTime: '2026-12-07T23:00:00Z'), 'project': 'p-2'},
        entry('t-3', 'Time', atTime: '2026-12-08T00:00:00Z'),
        entry('t-4', 'Time'),
      ],
    );
    final book = await ProjectRepository(door.call).dated('ws', DateTime.utc(2026, 12), DateTime.utc(2026, 12, 8));
    expect(book.entries.map((e) => e.id), ['t-1', 't-2']);
  });

  test('no page asks for the whole book', () {
    final asks = RegExp(r"_run\([^)]*'list'|projects\(w, 'list'");
    final files = [
      for (final folder in const ['lib/features/projects', 'lib/app', 'lib/core/demo'])
        ...Directory(folder).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')),
    ];
    expect(files.length, greaterThan(50));
    expect([for (final f in files) if (asks.hasMatch(f.readAsStringSync())) f.path], isEmpty);
  });
}
