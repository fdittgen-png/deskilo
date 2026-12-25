// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The projects' rules without widgets: what a typed number must be, which
// day an editor opens on, what a project adds up to, and the book read from
// the projects door (an entry kind the app does not know is a failed read,
// never a dropped row).
import 'package:deskilo/features/projects/data/project_repository.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/domain/project_amount.dart';
import 'package:deskilo/features/projects/domain/project_dates.dart';
import 'package:deskilo/features/projects/domain/project_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

const _project = Project(
  id: 'p',
  title: 'Website',
  category: 'Design',
  customer: 'c',
  starts: '2026-12-10',
);

ProjectEntry _entry(ProjectKind kind, {int minutes = 60, num? sell}) =>
    ProjectEntry(
      id: kind.name,
      project: 'p',
      kind: kind,
      label: 'Design',
      day: '2026-12-12',
      minutes: minutes,
      sell: sell == null ? null : projectAmount(sell),
    );

void main() {
  test('a typed value is required, whole or an amount of two decimals', () {
    expect(projectFieldProblem(' '), ProjectFieldProblem.required);
    expect(projectFieldProblem('', optional: true), isNull);
    expect(
      projectFieldProblem('0', whole: true),
      ProjectFieldProblem.wholeNumber,
    );
    expect(projectFieldProblem('12', whole: true), isNull);
    expect(projectFieldProblem('1,25', decimals: 2), isNull);
    expect(
      projectFieldProblem('1.255', decimals: 2),
      ProjectFieldProblem.amount,
    );
    expect(projectFieldProblem('0', decimals: 2), ProjectFieldProblem.amount);
    expect(projectNumberText(' 1,5 '), '1.5');
  });

  test('an editor opens on the chosen day, or on the project start before '
      'it and always for a partner', () {
    final day = DateTime(2026, 12, 12);
    expect(projectEditorDay(ProjectKind.time, day, null), day);
    expect(projectEditorDay(ProjectKind.time, day, _project), day);
    expect(
      projectEditorDay(ProjectKind.time, DateTime(2026, 12), _project),
      DateTime(2026, 12, 10),
    );
    expect(
      projectEditorDay(ProjectKind.partner, day, _project),
      DateTime(2026, 12, 10),
    );
  });

  test('a project adds up its time and its net sales', () {
    final entries = [
      _entry(ProjectKind.time, minutes: 90, sell: 80),
      _entry(ProjectKind.sale, sell: 50),
      _entry(ProjectKind.event, minutes: 30),
    ];
    expect(projectMinutes(entries), 90);
    expect(projectNetSales(entries, 2), projectAmount(170));
  });

  test('a period is counted in a unit only where it is a whole number of it', () {
    final start = DateTime(2026, 12, 7);
    for (final unit in ProjectDurationUnit.values) {
      for (final n in [1, 2, 14]) {
        expect(projectDuration(start, projectEnd(start, n, unit), unit), n, reason: '$n $unit');
      }
    }
    expect(projectDuration(start, DateTime(2026, 12, 14), ProjectDurationUnit.weeks), isNull);
    expect(projectDuration(start, DateTime(2026, 12, 31), ProjectDurationUnit.months), isNull);
    expect(projectDuration(start, DateTime(2026, 12, 6), ProjectDurationUnit.days), isNull);
    expect(projectDuration(DateTime(2027, 3), DateTime(2027, 3, 31), ProjectDurationUnit.days), 31);
  });

  test(
    'the book is read from the door; an unknown kind keeps its name, offers nothing and counts in no total',
    () async {
      final door = FakeProjectDoor(
        entries: [entry('t', 'Time', atTime: '2026-12-12T09:00:00Z')],
      );
      final book = await ProjectRepository(door.call).book(ws);
      expect(book.projects.single.budget, projectAmount(1000));
      final time = book.entries.single;
      expect(time.kind, ProjectKind.time);
      expect(time.billable, isTrue);
      expect(book.timedBetween(DateTime.utc(2026, 12, 12), DateTime.utc(2026, 12, 13)), [time]);
      expect(book.timedBetween(DateTime.utc(2026, 12, 12, 10), DateTime.utc(2026, 12, 13)), isEmpty, reason: 'half-open range');

      door.entries.add(entry('x', 'Mystery', supplier: 's-1'));
      final entries = (await ProjectRepository(door.call).book(ws)).entries;
      final x = entries.last;
      expect((x.kind, x.kindName, x.label), (ProjectKind.unknown, 'Mystery', 'Design'));
      expect([x.billable, x.loggable, x.removable, x.timed], everyElement(isFalse));
      expect(projectInvoiceable(entries), [entries.first]);
      expect(projectMinutes(entries), 90);
      expect(projectNetSales(entries, 2), projectAmount(120));
    },
  );
}
