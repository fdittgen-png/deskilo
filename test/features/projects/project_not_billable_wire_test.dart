// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the app asks of the projects' door for time that is not billable, and what it reads of a member's rate.
import 'package:deskilo/features/projects/data/member_time_repository.dart';
import 'package:deskilo/features/projects/data/project_repository.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/domain/project_draft.dart';
import 'package:deskilo/features/projects/domain/project_milestone_pick.dart';
import 'package:flutter_test/flutter_test.dart';

/// Two hours of work with a price typed, [billable] or not.
ProjectEntryDraft _hours({required bool billable, ProjectMilestonePick? milestone}) => ProjectEntryDraft(
  id: 'e-1',
  kind: ProjectKind.time,
  project: 'p-1',
  label: 'Accounts',
  day: DateTime(2026, 3, 10),
  minutes: 120,
  sell: '80',
  billable: billable,
  milestone: milestone,
);

void main() {
  final sent = <Map<String, Object?>>[];
  var answer = <String, Object?>{};
  setUp(sent.clear);
  final repository = ProjectRepository((_, _, data) async {
    sent.add(data);
    return answer;
  });

  test('time that is not billable is sent without its price, also under a new id', () async {
    await repository.add('w', _hours(billable: false).under('e-2'), converting: false);
    expect((sent.single['id'], sent.single['billable'], sent.single['sell']), ('e-2', false, null));
  });

  test('under a milestone only billable time says that it is invoiced beside the price', () async {
    for (final billable in [true, false]) {
      final pick = ProjectMilestonePick(null)
        ..choose('m-1')
        ..sayExtra(extra: true);
      await repository.add('w', _hours(billable: billable, milestone: pick), converting: false);
    }
    expect([for (final s in sent) (s['milestone'], s['extra'])], [('m-1', true), ('m-1', null)]);
  });

  test('billable time is sent as before', () async {
    await repository.add('w', _hours(billable: true), converting: false);
    expect((sent.single.containsKey('billable'), sent.single['sell']), (false, '80'));
  });

  test('a price goes with the word that makes time billable, and only where there is one', () async {
    const entry = ProjectEntry(id: 'e-1', project: 'p-1', kind: ProjectKind.time, label: 'A', day: '2026-03-10', minutes: 60);
    await repository.setBillable('w', entry, billable: true, sell: '50');
    await repository.setBillable('w', entry, billable: true);
    expect([for (final s in sent) s['sell']], ['50', null]);
    expect(sent.last.containsKey('sell'), isFalse);
  });

  test('a member reads whether they have a rate; a server that says nothing of it counts as before', () async {
    Future<bool> rated(Map<String, Object?> more) async {
      answer = {
        'projects': [
          {'id': 'p-1', 'title': 'Fair', 'starts': '2026-03-01', 'ends': null, 'closed_on': null, ...more},
        ],
        'entries': const <Object?>[],
        'events': const <Object?>[],
      };
      return (await MemberTimeRepository((_, _, _) async => answer).mine('w')).projects.single.rated;
    }

    expect([await rated({'rated': true}), await rated({'rated': false}), await rated({})], [true, false, true]);
  });
}
