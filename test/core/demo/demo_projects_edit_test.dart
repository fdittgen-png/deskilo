// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's projects door changes a project as the server does: the values
// are filed under the project's id (an amount becomes a number), and a
// change is refused for an unknown project or a period that would leave
// entries outside it (DKG11, naming how many), leaving the project as it was.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_projects.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/projects/application/project_period_refusal.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _project({String starts = '2026-11-01', String? ends}) => {
  'id': 'p-1',
  'title': 'Website',
  'category': 'Mentoring',
  'category_id': null,
  'customer': 'c-1',
  'starts': starts,
  'ends': ends,
  'hours': 10,
  'budget': '1000',
};

void main() {
  test('a change is filed; an unknown project or an entry left outside the '
      'period is refused', () async {
    final door = demoProjects(
      () => throw StateError('no sales in this test'),
      () => throw StateError('no purchases in this test'),
    );
    await door('w', 'create', _project());
    await door('w', 'add', {
      'id': 'e-1',
      'project': 'p-1',
      'kind': 'Time',
      'label': 'Design',
      'day': '2026-11-10',
      'minutes': 60,
      'sell': '80',
    });

    await door('w', 'update', {
      ..._project(ends: '2026-12-31'),
      'title': 'Website relaunch',
      'category': 'Design',
      'category_id': 'cat-1',
      'budget': '1500.5',
    });
    final book = await door('w', 'list', {});
    final p = (book['projects']! as List).single as Map<String, Object?>;
    expect(p['title'], 'Website relaunch');
    expect(p['category_id'], 'cat-1');
    expect(p['ends'], '2026-12-31');
    expect(p['budget'], 1500.5);

    await expectLater(
      door('w', 'update', {..._project(), 'id': 'p-2'}),
      throwsStateError,
    );
    await expectLater(
      door('w', 'update', _project(starts: '2026-11-15')),
      throwsA(
        isA<Refusal>()
            .having((r) => r.code, 'code', DkCode.dkg11)
            .having(entriesOutsideProject, 'entries outside', 1),
      ),
    );
    final after = await door('w', 'list', {});
    final kept = (after['projects']! as List).single as Map<String, Object?>;
    expect(kept['starts'], '2026-11-01');
    expect(kept['title'], 'Website relaunch');
  });
}
