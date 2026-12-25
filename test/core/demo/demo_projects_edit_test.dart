// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's projects door changes a project as the server does: the values
// are filed under the project's id (an amount becomes a number), and a
// change is refused for an unknown project or a period that would leave
// entries outside it (DKG11, naming how many), leaving the project as it was.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_projects.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/domain/purchase_draft.dart';
import 'package:deskilo/features/projects/application/project_refusal.dart';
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

/// The Demo's purchases, which keep the drafts they were given.
class _Bills extends FakePurchaseRepository {
  final drafts = <PurchaseDraft>[];

  @override
  Future<String> saveDraft(String workspaceId, String requestId, PurchaseDraft draft) {
    drafts.add(draft);
    return super.saveDraft(workspaceId, requestId, draft);
  }
}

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

  test('the bill of a cost before VAT states its VAT; a cost with VAT is the amount of the bill', () async {
    final purchases = _Bills();
    final door = demoProjects(
      () => DemoMoney().standaloneInvoiceCommands,
      () => purchases,
      vatPercent: () => 20,
    );
    await door('w', 'create', {..._project(), 'category': null});
    for (final (id, cost) in [('b-1', {'cost_net': '52.50'}), ('b-2', {'cost': '40'})]) {
      await door('w', 'add', {
        'id': id,
        'project': 'p-1',
        'kind': 'Purchase',
        'label': 'Timber',
        'day': '2026-11-10',
        'minutes': 1,
        'supplier': 's-1',
        ...cost,
      });
      await door('w', 'bill', {'id': id, 'project': 'p-1'});
    }
    expect(purchases.drafts.cast<PurchaseBillDraft>().map((b) => (b.grossCents, b.lines.single.taxCents)), [(6300, 1050), (4000, null)]);
  });

  test('a request sent again is answered as carried out; other content under its id is refused', () async {
    final door = demoProjects(
      () => throw StateError('no sales in this test'),
      () => throw StateError('no purchases in this test'),
    );
    Matcher refusal(String code, [String? detail]) => throwsA(
      isA<Refusal>()
          .having((r) => r.code, 'code', code)
          .having((r) => r.details, 'details', detail == null ? anything : contains(detail)),
    );
    final event = {
      'id': 'e-1', 'project': 'p-1', 'kind': 'Event', 'label': 'Review', 'day': '2026-11-10', 'minutes': 60,
      'at_time': '2026-11-10T09:00:00Z', //
    };
    final time = {...event, 'kind': 'Time', 'sell': '80'};

    expect(await door('w', 'create', _project()), isEmpty);
    expect(await door('w', 'create', _project()), {'replayed': true});
    await expectLater(door('w', 'create', {..._project(), 'title': 'Shop'}), refusal(DkCode.dkg30));
    await expectLater(
      door('w', 'update', {..._project(), 'budget': '10.005'}),
      refusal(DkCode.dkg11, '"reason":"precision","digits":2'),
    );

    expect(await door('w', 'add', event), isEmpty);
    expect(await door('w', 'add', event), {'replayed': true});
    await expectLater(door('w', 'add', {...event, 'label': 'Call'}), refusal(DkCode.dkg30));

    expect(await door('w', 'convert', time), isEmpty);
    expect(await door('w', 'convert', time), {'replayed': true});
    await expectLater(door('w', 'convert', {...time, 'sell': '95'}), refusal(DkCode.dk409, 'event_changed'));

    final key = {'id': 'e-1', 'project': 'p-1'};
    expect(await door('w', 'remove', key), isEmpty);
    expect(await door('w', 'remove', key), {'replayed': true});
    final book = await door('w', 'list', {});
    expect(book['projects'], hasLength(1));
    expect(book['entries'], isEmpty);
  });
}
