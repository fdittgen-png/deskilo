// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The price of an hour or a sale on a project of the Demo with the VAT in it, in the server's rules: the invoice says the
// price as it was typed, and the sales of the project are what that invoice says before VAT, to the cent.
import 'dart:convert';

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_projects.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// One project of a business that charges 20 % VAT, over a money store of its own.
class _Desk {
  final money = DemoMoney()..vatRates = const [VatRate(id: 'v-20', label: 'Standard', percent: 20, isDefault: true)];
  late final door = demoProjects(() => money.standaloneInvoiceCommands, FakePurchaseRepository.new);

  /// Makes the project p-1.
  Future<void> start() => door('w', 'create', {
    'id': 'p-1', 'title': 'Website', 'category': null, 'category_id': null, 'customer': 'c-1', //
    'starts': '2026-05-01', 'ends': null, 'hours': null, 'budget': null,
  });

  /// Carries out [op] on the project, with [more].
  Future<ProjectRow> ask(String op, [ProjectRow more = const {}]) => door('w', op, {'project': 'p-1', ...more});

  /// Records [minutes] at [price], with what [more] says.
  Future<ProjectRow> work(String id, int minutes, String? price, [ProjectRow more = const {}]) => ask('add', {
    'id': id, 'kind': 'Time', 'label': id, 'day': '2026-05-13', 'minutes': minutes, 'sell': price, ...more, //
  });

  /// The entry [id] as the page of the project reads it.
  Future<ProjectRow> entry(String id) async =>
      ((await ask('entries'))['entries']! as List).cast<ProjectRow>().firstWhere((e) => e['id'] == id);

  /// The figure [name] of the sales.
  Future<Object?> sales(String name) async => ((await ask('overview'))['sales']! as ProjectRow)[name];

  /// Everything that is ready invoiced and issued.
  Future<Invoice> invoiced() async {
    final draft = (await ask('invoice', {'request_id': 'r-1'}))['draft_id']! as String;
    final commands = money.standaloneInvoiceCommands;
    final issued = await commands.issue(
      workspaceId: 'w',
      draftId: draft,
      revision: commands.drafts[draft]!.revision,
      requestId: 'issue',
    );
    return money.invoices.firstWhere((i) => i.id == issued.invoiceId);
  }
}

/// What [invoice] says before VAT.
int _net(Invoice invoice) => invoice.vatTotals.fold(0, (sum, t) => sum + t.netCents);

/// A refusal of the field [name] for [reason].
Matcher _refuses(String name, String reason) => throwsA(
  isA<Refusal>().having((r) {
    final said = jsonDecode('${r.details}') as Map<String, Object?>;
    return (said['field'], said['reason']);
  }, 'details', (name, reason)),
);

void main() {
  late _Desk desk;
  setUp(() async => (desk = _Desk()).start());

  test('120 hours at 50.00 with 20 % VAT in it are 6,000.00 on the invoice and sales of 5,000.00', () async {
    await desk.work('a', 7200, '50', {'sell_gross': true});
    final entry = await desk.entry('a');
    expect((entry['sell'], entry['sell_gross'], entry['sell_net']), (50, true, 500000));
    expect(await desk.sales('ready'), 500000);
    final invoice = await desk.invoiced();
    expect((invoice.totalCents, _net(invoice)), (600000, 500000));
    expect(await desk.sales('invoiced'), 500000);
  });

  test('odd amounts, prices with and without VAT beside each other: the sales are what the invoice says before VAT', () async {
    for (var n = 1; n <= 60; n++) {
      await desk.work('t-$n', 7 + n * 11, (33.33 + n * 0.07).toStringAsFixed(2), {if (n % 3 != 0) 'sell_gross': true});
    }
    for (var n = 1; n <= 20; n++) {
      await desk.work('s-$n', 1, (7.77 + n * 0.13).toStringAsFixed(2), {
        'kind': 'Sale',
        'quantity': '$n',
        if (n.isEven) 'sell_gross': true,
      });
    }
    final ready = await desk.sales('ready');
    expect(_net(await desk.invoiced()), ready);
    expect(await desk.sales('invoiced'), ready);
  });

  test('a price given later brings the choice, and the same number without it is another price', () async {
    await desk.work('a', 60, null, {'billable': false});
    final price = {'id': 'a', 'billable': true, 'sell': '60', 'sell_gross': true};
    await desk.ask('set_billable', price);
    expect(await desk.sales('ready'), 5000);
    expect((await desk.ask('set_billable', price))['replayed'], isTrue);
    expect((await desk.ask('set_billable', {...price}..remove('sell')))['replayed'], isTrue, reason: 'it names no other price');
    await expectLater(desk.ask('set_billable', {...price}..remove('sell_gross')), _refuses('sell', 'unexpected'));
  });

  test('without a price, and for who is on the team, the choice is refused', () async {
    await expectLater(desk.work('a', 60, null, {'billable': false, 'sell_gross': true}), _refuses('sell_gross', 'unexpected'));
    await expectLater(desk.work('b', 1, '50', {'kind': 'Partner', 'sell_gross': true}), _refuses('sell_gross', 'unexpected'));
  });

  test('an entry with a price before VAT says nothing of it', () async {
    await desk.work('a', 60, '50');
    final entry = await desk.entry('a');
    expect(entry.keys.where((k) => k.startsWith('sell_')), isEmpty);
  });
}
