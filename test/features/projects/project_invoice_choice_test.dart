// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The choice of the work for an invoice without widgets: what is offered and ticked, the sums, the bills of the
// suppliers, the service date, the limit of an invoice, and the request that is asked again.
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/domain/project_amount.dart';
import 'package:deskilo/features/projects/domain/project_invoice_choice.dart';
import 'package:flutter_test/flutter_test.dart';

const _today = '2026-12-12';

/// A sale of 100.00 on [day] that is [state].
ProjectEntry _sale(
  String id, {
  String day = _today,
  ProjectEntryState state = ProjectEntryState.ready,
  String? supplier,
  num? costNet,
  num? cost,
  String? bill,
}) => ProjectEntry(
  id: id,
  project: 'p',
  kind: ProjectKind.sale,
  label: id,
  day: day,
  minutes: 1,
  state: state,
  supplier: supplier,
  sell: projectAmount(100),
  costNet: costNet == null ? null : projectAmount(costNet),
  cost: cost == null ? null : projectAmount(cost),
  bill: bill,
);

void main() {
  test('ready up to today is ticked, a later day is not, the rest is not offered', () {
    final c = ProjectInvoiceChoice.of([
      _sale('later', day: '2026-12-13'),
      _sale('b'),
      _sale('a', day: '2026-12-01'),
      _sale('draft', state: ProjectEntryState.inReview),
      _sale('free', state: ProjectEntryState.notBillable),
      _sale('done', state: ProjectEntryState.invoiced),
      _sale('new', state: ProjectEntryState.unknown),
    ], today: _today);
    expect(c.now.map((e) => e.id), ['a', 'b']);
    expect(c.later.map((e) => e.id), ['later']);
    expect(c.withheld.map((e) => e.id), ['draft', 'free', 'new']);
    expect(c.ticked, {'a', 'b'});
    expect((c.invoiced, c.all), (1, null));
    expect((c.total(2), c.serviceDay, c.servedLater), (projectAmount(200), _today, false));

    final all = c.withAll(ticked: true);
    expect((all.all, all.serviceDay, all.servedLater), (true, '2026-12-13', true));
    final none = c.withAll(ticked: false);
    expect((none.all, none.serviceDay, none.total(2)), (false, null, projectAmount(0)));
  });

  test('one bill for each supplier whose ticked work has none, and the costs that hold their VAT are counted', () {
    final c = ProjectInvoiceChoice.of([
      _sale('a', supplier: 's-1', costNet: 70.5),
      _sale('b', supplier: 's-1', costNet: 9.25),
      _sale('c', supplier: 's-2', cost: 12),
      _sale('d', supplier: 's-3', costNet: 5, bill: 'b-1'),
    ], today: _today);
    expect(c.bills(2), [
      (supplier: 's-1', total: projectAmount(79.75), withVat: 0),
      (supplier: 's-2', total: projectAmount(12), withVat: 1),
    ]);
    expect(c.without(['a', 'b']).bills(2).map((b) => b.supplier), ['s-2']);
  });

  test('an invoice has room for a hundred lines: the oldest are ticked, one more is refused', () {
    final c = ProjectInvoiceChoice.of([for (var i = 0; i < 101; i++) _sale('e-${'$i'.padLeft(3, '0')}')], today: _today);
    expect((c.ticked.length, c.full, c.all, c.ticked.contains('e-100')), (100, true, true, false));
    expect(c.toggled('e-100'), isNull);
    expect(c.toggled('e-000')!.toggled('e-100')!.ticked, hasLength(100));
  });

  test('read again, the other ticks stay and what is new is not ticked', () {
    final c = ProjectInvoiceChoice.of([_sale('a'), _sale('b')], today: _today);
    final now = c.onto([_sale('a', state: ProjectEntryState.inReview), _sale('b'), _sale('n')], today: _today);
    expect(now.ticked, {'b'});
  });

  test('the same choice asks under the same id until an answer came', () {
    var n = 0;
    String next() => 'r-${++n}';
    final request = ProjectInvoiceRequest();
    expect(request.idFor('p', {'a', 'b'}, bills: true, newId: next), 'r-1');
    expect(request.idFor('p', {'b', 'a'}, bills: true, newId: next), 'r-1');
    expect(request.asks('p', {'a', 'b'}, bills: true), isTrue);
    expect(request.idFor('p', {'a'}, bills: true, newId: next), 'r-2');
    expect(request.idFor('p', {'a'}, bills: false, newId: next), 'r-3');
    request.answered();
    expect(request.open, isFalse);
    expect(request.idFor('p', {'a'}, bills: false, newId: next), 'r-4');
  });
}
