// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a project stands, as the server answers it: read whole, and with each part it may leave out missing. What is not
// answered is not known, never a zero.
import 'package:deskilo/features/projects/data/project_repository.dart';
import 'package:deskilo/features/projects/domain/project_document.dart';
import 'package:deskilo/features/projects/domain/project_overview.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonShapeException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// An answer with everything a server may say.
const ProjectRow _whole = {
  'hours_planned': 24,
  'minutes_posted': 960,
  'sales_budget': 200000,
  'budget_state': 'within',
  'sales': {'planned': 50000, 'ready': 128000, 'in_review': 100, 'invoiced': 20, 'paid': 3},
  'on_void_invoice': 1,
  'unpaid': 9600,
  'next': {'id': 'e-1', 'label': 'Review', 'day': '2026-12-26', 'at_time': '2026-12-26T08:00:00+00:00', 'minutes': 60},
  'cost_budget': 100000,
  'cost': 84000,
  'costs_with_vat': 0,
  'margin': 44000,
  'cost_state': 'over',
};

/// [_whole] without [key].
ProjectRow _without(String key) => {..._whole}..remove(key);

/// What the app reads of [answer]; the calls it makes land in [calls].
Future<ProjectOverview> _read(ProjectRow answer, [List<Object?>? calls]) => ProjectRepository((w, op, data) async {
  calls?.add((w, op, data['project']));
  return answer;
}).overview('ws-1', 'p-1');

void main() {
  test('the whole answer is read, and asked for one project', () async {
    final calls = <Object?>[];
    final o = await _read(_whole, calls);
    expect(calls, [('ws-1', 'overview', 'p-1')]);
    expect((o.hoursPlanned, o.minutesPosted, o.unpaid, o.onVoidInvoice), (24, 960, 9600, 1));
    expect((o.salesBudget, o.budgetState), (200000, ProjectBudgetState.within));
    expect(
      (o.sales.planned, o.sales.ready, o.sales.inReview, o.sales.invoiced, o.sales.paid),
      (50000, 128000, 100, 20, 3),
    );
    expect(o.sales.done, 128123, reason: 'what is not only planned');
    final next = o.next!;
    expect((next.id, next.label, next.day, next.minutes), ('e-1', 'Review', '2026-12-26', 60));
    expect(next.atTime!.isAtSameMomentAs(DateTime.utc(2026, 12, 26, 8)), isTrue);
    final costs = o.costs!;
    expect((costs.cost, costs.budget, costs.withVat, costs.margin), (84000, 100000, 0, 44000));
    expect(costs.budgetState, ProjectBudgetState.over);
  });

  test('what the server leaves out is not known, and the rest stands', () async {
    final missing = <String, Object? Function(ProjectOverview)>{
      'hours_planned': (o) => o.hoursPlanned,
      'sales_budget': (o) => o.salesBudget,
      'budget_state': (o) => o.budgetState,
      'next': (o) => o.next,
      'cost': (o) => o.costs,
      'cost_budget': (o) => o.costs!.budget,
      'margin': (o) => o.costs!.margin,
      'cost_state': (o) => o.costs!.budgetState,
    };
    for (final MapEntry(:key, value: read) in missing.entries) {
      final whole = await _read(_whole), less = await _read(_without(key));
      expect(read(whole), isNotNull, reason: key);
      expect(read(less), isNull, reason: key);
      expect((less.minutesPosted, less.unpaid, less.sales.ready), (960, 9600, 128000), reason: key);
    }
    expect((await _read(_without('on_void_invoice'))).onVoidInvoice, 0, reason: 'named only when there is one');
  });

  test('the orders and the documents in another currency are read where the server names them', () async {
    final before = await _read(_whole);
    expect((before.orders, before.inOtherCurrency), (null, 0));
    final o = await _read({
      ..._whole,
      'orders': {'ordered': 952000, 'invoiced': 400000, 'paid': 100},
      'in_other_currency': 2,
    });
    expect((o.orders!.ordered, o.orders!.invoiced, o.inOtherCurrency), (952000, 400000, 2));
  });

  test('a document says what it has, and how many are left out is read', () async {
    final asked = <Object?>[];
    final read = await ProjectRepository((w, op, data) async {
      asked.add((op, data));
      return {
        'documents': [
          {'kind': 'bill', 'id': 'b-1', 'day': '2026-12-26', 'currency': 'EUR', 'state': 'pending'},
        ],
        'rest': 4,
      };
    }).documents('ws-1', 'p-1');
    expect(asked.single, isA<(String, ProjectRow)>().having((a) => (a.$1, a.$2['project']), 'asked', ('documents', 'p-1')));
    final bill = read.listed.single;
    expect((bill.kind, bill.number, bill.netMinor, bill.state), (ProjectDocumentKind.bill, null, null, 'pending'));
    expect(read.count, 5);
  });

  test('the next event says who does it, and one of the whole day has no hour', () async {
    expect((await _read(_whole)).next!.worker, isNull, reason: 'nobody, or a server of before');
    final next = {'id': 'e-1', 'label': 'Review', 'day': '2026-12-26', 'minutes': 60, 'worker': 'm-2'};
    final read = (await _read({..._whole, 'next': next})).next!;
    expect((read.atTime, read.worker, read.day), (null, 'm-2', '2026-12-26'));
  });

  test('a state this app does not know says nothing', () async {
    expect((await _read({..._whole, 'budget_state': 'at_risk'})).budgetState, isNull);
  });

  test('an answer without what every server gives is a failure, never a zero', () async {
    for (final key in ['minutes_posted', 'sales', 'unpaid', 'costs_with_vat']) {
      await expectLater(_read(_without(key)), throwsA(isA<JsonShapeException>()), reason: key);
    }
    for (final part in ['planned', 'ready', 'in_review', 'invoiced', 'paid']) {
      final sales = {..._whole['sales']! as ProjectRow}..remove(part);
      await expectLater(_read({..._whole, 'sales': sales}), throwsA(isA<JsonShapeException>()), reason: part);
    }
  });

  test('a read that failed is made again when asked, for its own project alone', () async {
    var fail = true;
    final asked = <Object?>[];
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        projectCommandProvider.overrideWithValue((w, op, data) async {
          asked.add(data['project']);
          if (fail) throw StateError('no answer');
          return _whole;
        }),
      ],
    );
    addTearDown(container.dispose);
    final provider = projectOverviewProvider((workspaceId: 'ws-1', project: 'p-1'));
    container.listen(provider, (_, _) {}, onError: (_, _) {});
    await expectLater(container.read(provider.future), throwsStateError);
    fail = false;
    container.invalidate(provider);
    expect((await container.read(provider.future)).sales.ready, 128000);
    expect(asked, ['p-1', 'p-1']);
  });
}
