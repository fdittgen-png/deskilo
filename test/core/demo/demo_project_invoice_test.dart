// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What of a project goes on an invoice, as the Demo's door answers it in the server's rules: how far each time and sale
// is, the chosen ones on one draft, one bill for each supplier, work that is not billed, goods on a sale, and a closed
// project.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/data/server_error.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_projects.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

/// The day the Demo stands on.
const _today = '2026-05-13';

/// One item the business keeps, counted in pieces.
class _Goods implements DemoInvoiceGoods {
  @override
  bool sells(String itemId) => itemId == 'lamp';

  @override
  String? unitOf(String itemId) => sells(itemId) ? 'piece' : null;

  @override
  ExactQuantity? inInventoryUnit(String itemId, String unit, ExactQuantity quantity) =>
      unit == 'piece' ? quantity : null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// One project of one business over a money store of its own. The business charges 20 % VAT.
class _Desk {
  final money = DemoMoney()..vatRates = const [VatRate(id: 'v-20', label: 'Standard', percent: 20, isDefault: true)];
  final purchases = FakePurchaseRepository();
  late final door = demoProjects(() => money.standaloneInvoiceCommands, () => purchases);

  /// Makes the project p-1.
  Future<void> start() => door('w', 'create', {
    'id': 'p-1', 'title': 'Website', 'category': null, 'category_id': null, 'customer': 'c-1', //
    'starts': '2026-05-01', 'ends': null, 'hours': null, 'budget': null,
  });

  /// Records an hour at 90.00 of today, unless [more] says otherwise.
  Future<void> work(String id, [ProjectRow more = const {}]) => door('w', 'add', {
    'id': id,
    'project': 'p-1',
    'kind': 'Time',
    'label': id,
    'day': _today,
    'minutes': 60,
    'sell': '90',
    ...more,
  });

  /// Sells [id] at 135.00, with what [more] says of it.
  Future<void> sale(String id, [ProjectRow more = const {}]) =>
      work(id, {'kind': 'Sale', 'minutes': 1, 'sell': '135', ...more});

  /// Carries out [op] on the project, with [more].
  Future<ProjectRow> ask(String op, [ProjectRow more = const {}]) => door('w', op, {'project': 'p-1', ...more});

  /// The entry [id] as the list answers it.
  Future<ProjectRow> entry(String id) async =>
      ((await door('w', 'list', {}))['entries']! as List).cast<ProjectRow>().firstWhere((e) => e['id'] == id);

  /// The states of the entries [ids].
  Future<List<Object?>> states(List<String> ids) async => [for (final id in ids) (await entry(id))['state']];

  /// The sales of the overview, by how far they are.
  Future<ProjectRow> sales() async => (await ask('overview'))['sales']! as ProjectRow;

  /// Takes the line of [description] out of [draft], as the invoice editor does.
  Future<void> takeOut(String draft, String description) async {
    final held = money.standaloneInvoiceCommands.drafts[draft]!;
    await money.standaloneInvoiceCommands.saveDraft(
      workspaceId: 'w',
      draft: StandaloneDraft(
        draftId: draft,
        revision: held.revision,
        subjectMemberId: held.draft.subjectMemberId,
        serviceDate: held.draft.serviceDate,
        dueOn: held.draft.dueOn,
        lines: [
          for (final l in held.draft.lines)
            if (l.description != description) l,
        ],
      ),
    );
  }

  /// Issues [draft].
  Future<void> issue(String draft) => money.standaloneInvoiceCommands.issue(
    workspaceId: 'w',
    draftId: draft,
    revision: money.standaloneInvoiceCommands.drafts[draft]!.revision,
    requestId: 'issue-$draft',
  );
}

/// What the lines of the answered [draft] come to before VAT, in cents.
int _net(ProjectRow draft) => [
  for (final l in (draft['lines']! as List).cast<ProjectRow>())
    (double.parse('${l['quantity']}') * double.parse('${l['unit_price']}') * 100).round(),
].fold(0, (sum, n) => sum + n);

/// The refusal [act] ends in, by its keys.
Future<ProjectRow> _refused(Future<Object?> act) async {
  try {
    await act;
  } on Object catch (e) {
    return jsonDecode(serverErrorDetails(e)!) as ProjectRow;
  }
  fail('it was not refused');
}

void main() {
  late _Desk desk;
  setUp(() async => (desk = _Desk()).start());

  /// The project of the owner's example: 2,160.00 of work, of which one time is 540.00.
  Future<void> example() async {
    await desk.work('build', {'minutes': 900});
    await desk.work('later', {'minutes': 360});
    await desk.sale('lamps', {'quantity': '2'});
  }

  test('the line left out is offered next time, once', () async {
    await example();
    expect((await desk.sales())['ready'], 216000);

    final first = await desk.ask('invoice', {
      'request_id': 'r-1',
      'entries': ['build', 'lamps'],
    });
    expect(_net(first), 162000);
    expect(await desk.states(['build', 'lamps', 'later']), ['in_review', 'in_review', 'ready']);
    expect(await desk.sales(), containsPair('ready', 54000));
    expect(await desk.sales(), containsPair('in_review', 162000));

    await desk.issue(first['draft_id']! as String);
    expect(await desk.states(['build', 'lamps', 'later']), ['invoiced', 'invoiced', 'ready']);
    // an app that names no choice takes what is ready
    expect(_net(await desk.ask('invoice', {'request_id': 'r-2'})), 54000);
    expect(await _refused(desk.ask('invoice', {'request_id': 'r-3'})), {'field': 'entries', 'reason': 'none_open'});
  });

  test('a line taken out of a draft is ready again and names no draft', () async {
    await example();
    final draft = (await desk.ask('invoice'))['draft_id']! as String;
    await desk.takeOut(draft, 'Website · later');
    final later = await desk.entry('later');
    expect((later['state'], later['invoice']), ('ready', null));
    expect(later.containsKey('invoice_line'), isFalse);
    expect(await desk.sales(), containsPair('ready', 54000));
    expect(_net(await desk.ask('invoice')), 54000);
    expect(await desk.states(['build', 'later']), ['in_review', 'in_review']);
  });

  test('the same request is answered with its draft and bills; with another choice it is refused', () async {
    await desk.work('build', {'supplier': 's-1', 'cost_net': '70'});
    await desk.work('later');
    final first = await desk.ask('invoice', {
      'request_id': 'r-1',
      'entries': ['later', 'build'],
    });
    final again = await desk.ask('invoice', {
      'request_id': 'r-1',
      'entries': ['build', 'later'],
    });
    expect(again, {...first, 'replayed': true});
    expect(again['bills'], hasLength(1));
    await expectLater(
      desk.ask('invoice', {
        'request_id': 'r-1',
        'entries': ['build'],
      }),
      throwsA(predicate((e) => serverErrorCode(e!) == DkCode.dkg30)),
    );
  });

  test('what is not ready is refused by name, with its draft', () async {
    await desk.work('build');
    await desk.work('gift');
    await desk.ask('set_billable', {'id': 'gift', 'billable': false});
    final draft = (await desk.ask('invoice'))['draft_id'];
    expect(
      await _refused(
        desk.ask('invoice', {
          'entries': ['nowhere', 'gift', 'build'],
        }),
      ),
      {
        'field': 'entries',
        'reason': 'not_ready',
        'entries': [
          {'id': 'build', 'state': 'in_review', 'draft': draft},
          {'id': 'gift', 'state': 'not_billable'},
          {'id': 'nowhere', 'state': 'unknown'},
        ],
      },
    );
  });

  test('an invoice takes a hundred lines', () async {
    for (var i = 0; i < 101; i++) {
      await desk.work('t-$i');
    }
    expect(
      await _refused(
        desk.ask('invoice', {
          'entries': [for (var i = 0; i < 101; i++) 't-$i'],
        }),
      ),
      {
        'field': 'entries', 'reason': 'too_many', 'most': 100, //
      },
    );
    expect((await desk.ask('invoice'))['lines'], hasLength(100));
    expect((await desk.ask('invoice'))['lines'], hasLength(1));
  });

  test('three entries of one supplier are one bill with a line each; later work joins it while it is open', () async {
    for (final id in ['a', 'b', 'c']) {
      await desk.work(id, {'minutes': 960, 'supplier': 's-1', 'cost_net': '70'});
    }
    final made = await desk.ask('invoice', {
      'entries': ['a', 'b', 'c'],
    });
    final bill = (made['bills']! as List).single as String;
    final held = await desk.purchases.fetchDetail('w', bill);
    expect(held.lines.map((l) => l.grossCents), [112000, 112000, 112000], reason: '3,360.00 together');
    expect((await desk.entry('b'))['bill'], bill);

    await desk.work('d', {'supplier': 's-1', 'cost_net': '70'});
    expect((await desk.ask('invoice'))['bills'], [bill]);
    expect((await desk.purchases.fetchDetail('w', bill)).lines, hasLength(4));
  });

  test('without the bills the work is invoiced, and its bill can be made later', () async {
    await desk.work('a', {'supplier': 's-1', 'cost_net': '70'});
    expect((await desk.ask('invoice', {'bills': false}))['bills'], isEmpty);
    final before = await desk.entry('a');
    expect((before['state'], before['bill']), ('in_review', null));
    await desk.ask('bill', {'id': 'a'});
    final after = await desk.entry('a');
    expect(after['invoice'], before['invoice']);
    expect(after['bill'], isNotNull);
  });

  test('work that is not billable is offered on no invoice and counts in no figure', () async {
    await desk.work('gift');
    await desk.work('call', {'kind': 'Event', 'sell': null});
    expect(await desk.ask('set_billable', {'id': 'gift', 'billable': false}), isEmpty);
    expect(await desk.ask('set_billable', {'id': 'gift', 'billable': false}), {'replayed': true});
    expect(await desk.states(['gift', 'call']), ['not_billable', null]);
    expect(await desk.sales(), containsPair('ready', 0));
    expect(await _refused(desk.ask('invoice')), containsPair('reason', 'none_open'));
    expect(await _refused(desk.ask('set_billable', {'id': 'call', 'billable': false})), {
      'field': 'id', 'reason': 'not_billable_kind', //
    });
    await desk.ask('set_billable', {'id': 'gift', 'billable': true});
    await desk.ask('invoice');
    expect(await _refused(desk.ask('set_billable', {'id': 'gift', 'billable': false})), {
      'field': 'id', 'reason': 'not_ready', 'state': 'in_review', //
    });
    expect(await _refused(desk.ask('remove', {'id': 'gift'})), {'field': 'op', 'reason': 'invalid'});
  });

  test('a sale has a quantity, a unit and an item, each refused by its name', () async {
    Future<ProjectRow> wrong(ProjectRow more) => _refused(desk.sale('s', more));
    expect(await wrong({'quantity': '0'}), {'field': 'quantity', 'reason': 'not_positive'});
    expect(await wrong({'quantity': '1000000000000'}), {'field': 'quantity', 'reason': 'too_large'});
    expect(await wrong({'quantity': '1.1234567'}), {'field': 'quantity', 'reason': 'precision', 'digits': 6});
    expect(await wrong({'unit': 'x' * 21}), {'field': 'unit', 'reason': 'too_long'});
    expect(await wrong({'variant': 'red'}), {'field': 'item', 'reason': 'missing'});
    expect(await wrong({'item': 'lamp'}), {'field': 'item', 'reason': 'goods_off'});
    expect(await _refused(desk.work('t', {'quantity': '2'})), {'field': 'quantity', 'reason': 'unexpected'});

    desk.money.standaloneInvoiceCommands.goods = _Goods();
    expect(await wrong({'item': 'chair'}), {'field': 'item', 'reason': 'unknown'});
    expect(await wrong({'item': 'lamp', 'variant': 'red'}), {'field': 'variant', 'reason': 'unknown'});
    expect(await wrong({'item': 'lamp', 'unit': 'drum'}), {'field': 'unit', 'reason': 'unknown'});

    await desk.sale('s', {'item': 'lamp', 'quantity': '4'});
    final kept = await desk.entry('s');
    expect((kept['quantity'], kept['unit'], kept['item']), (4, 'piece', 'lamp'));
    final line = ((await desk.ask('invoice'))['lines']! as List).single as ProjectRow;
    expect(line, containsPair('supply', 'goods'));
    expect(line, containsPair('item_id', 'lamp'));
    expect(line, containsPair('quantity', '4'));
  });

  test('a project closes when none of its work is left, and takes nothing more until it is opened again', () async {
    await desk.work('build');
    expect(await _refused(desk.ask('close_project')), {
      'field': 'project', 'reason': 'open_work', 'ready': 1, 'in_review': 0, 'awaiting': 0, //
    });
    final draft = await desk.ask('invoice', {'request_id': 'r-1'});
    expect(await _refused(desk.ask('close_project')), containsPair('in_review', 1));
    await desk.issue(draft['draft_id']! as String);
    expect(await desk.ask('close_project'), isEmpty);
    expect(await desk.ask('close_project'), {'replayed': true});

    final project = ((await desk.door('w', 'list', {}))['projects']! as List).single as ProjectRow;
    expect((project['closed_on'], project['revision']), (_today, 1));
    expect(await desk.ask('overview'), containsPair('closed_on', _today));
    const closed = {'field': 'project', 'reason': 'closed'};
    expect(await _refused(desk.work('more')), closed);
    expect(await _refused(desk.ask('invoice', {'request_id': 'r-2'})), closed);
    expect(await _refused(desk.ask('set_billable', {'id': 'build', 'billable': true})), closed);
    expect(await desk.ask('invoice', {'request_id': 'r-1'}), containsPair('replayed', true));

    expect(await desk.ask('reopen_project'), isEmpty);
    expect(await desk.ask('reopen_project'), {'replayed': true});
    await desk.work('more');
    expect(await desk.states(['more']), ['ready']);
  });
}
