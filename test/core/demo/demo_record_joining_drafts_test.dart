// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a customer of the Demo has besides classes and passes goes with them when their record is joined, and comes back when
// the two are separated: drafts of quotes and invoices, the codes they order by and their other addresses.
import 'package:deskilo/app/record_joining/record_joining_providers.dart';
import 'package:deskilo/core/demo/data/demo_record_joinings.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/data/money/demo_standalone_invoice_commands.dart';
import 'package:deskilo/core/demo/seed/demo_two_records_seed.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/parties/record_joining.dart';
import 'package:deskilo/features/money/domain/customer_address.dart';
import 'package:deskilo/features/money/domain/customer_item_code.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_item_code_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_visit.dart';

const _stays = demoTwiceCustomerId;
const _goes = demoTwiceAtDeskId;
const _line = StandaloneLine(description: 'Tea', quantity: '1', unitCode: 'piece', unitLabel: 'piece', unitPrice: '3.00');

void main() {
  late ProviderContainer look;
  late String ws;
  late DemoRecordJoinings joinings;
  late FakeCustomerQuoteRepository quotes;
  late FakeCustomerAddressRepository addresses;

  setUp(() async {
    look = await DemoVisit().startOver();
    addTearDown(look.dispose);
    ws = (await look.read(currentWorkspaceProvider.future))!.id;
    joinings = look.read(recordJoiningsProvider) as DemoRecordJoinings;
    (look.read(billingCustomerRepositoryProvider) as FakeBillingCustomerRepository).seed(ws, demoDelormeAgain);
    quotes = look.read(customerQuoteRepositoryProvider) as FakeCustomerQuoteRepository;
    addresses = (look.read(billingCustomerRepositoryProvider) as FakeBillingCustomerRepository).addresses;
  });

  /// What joining the record of the desk into the other would do now.
  Future<RecordJoinWay> way() async => (await joinings.preview(ws, one: _stays, other: _goes)).oneStays;

  /// Joins the two.
  Future<RecordJoined> join(String request) async =>
      joinings.join(ws, stays: _stays, goes: _goes, revision: (await way()).revision, requestId: request);

  /// The one row of [kind] goes to the record that stays and comes back; [held] lists the rows of a record.
  Future<void> goesAndReturns(String kind, Future<List<Object>> Function(String id) held) async {
    final [row] = await held(_goes);
    expect(await held(_stays), isEmpty);
    expect((await way()).effect.moves[kind], 1);
    final done = await join('r-1');
    expect(await held(_stays), [row]);
    expect(await held(_goes), isEmpty);
    await joinings.separate(ws, joiningId: done.id, requestId: 's-1');
    expect(await held(_stays), isEmpty);
    expect(await held(_goes), [row]);
  }

  /// Writes a draft of a quote for the record of the desk.
  void draftQuote() => quotes.seedDraft(
    ws, subjectId: _goes, lines: const [_line], issuedOn: DateTime(2026), validUntil: DateTime(2026, 2),
  );

  /// Another address of [subjectId] in [street].
  void address(String id, String subjectId, String street, {bool byDefault = false}) => addresses.seed(
    ws,
    CustomerAddress(
      id: id,
      subjectId: subjectId,
      draft: CustomerAddressDraft(
        label: id, recipient: 'Margaux Delorme', street: street, postalCode: '34120', city: 'Pézenas', countryCode: 'FR',
        defaultForDelivery: byDefault,
      ),
    ),
  );

  test('a draft of a quote goes to the record that stays and comes back', () async {
    draftQuote();
    await goesAndReturns('quote_drafts', (id) async => [for (final q in quotes.of(ws)) if (q.subjectId == id) q.id]);
  });

  test('a draft of an invoice goes to the record that stays and comes back', () async {
    final commands = look.read(standaloneInvoiceCommandsProvider) as DemoStandaloneInvoiceCommands;
    await commands.saveDraft(
      workspaceId: ws,
      draft: StandaloneDraft(
        subjectMemberId: _goes, serviceDate: DateTime(2026), dueOn: DateTime(2026, 2), lines: const [_line],
      ),
    );
    await goesAndReturns('drafts', (id) async => commands.draftsOf(id));
  });

  test('a code the customer orders by goes to the record that stays and comes back', () async {
    final codes = look.read(customerItemCodesPortProvider);
    await codes.save(
      ws,
      const CustomerItemCodeDraft(customerId: _goes, itemId: 'demo-item-mugs', code: 'DEL-1', preferred: true),
      requestId: 'code-1',
    );
    await goesAndReturns('item_codes', (id) async => [
      for (final c in await codes.codes(ws, customerId: id)) (c.code, c.preferred),
    ]);
  });

  test('another address goes to the record that stays and comes back', () async {
    address('home', _goes, '1 rue Neuve');
    await goesAndReturns('addresses', (id) async => [for (final a in addresses.inUse(ws, id)) a.id]);
  });

  test('an address both have stays, and the record that stays keeps its default one', () async {
    address('kept', _stays, '1 Rue Neuve', byDefault: true);
    address('same', _goes, '1 rue neuve ');
    address('other', _goes, '2 rue Haute', byDefault: true);
    List<(String, bool)> of(String id) => [for (final a in addresses.inUse(ws, id)) (a.id, a.draft.defaultForDelivery)];
    expect((await way()).effect.moves['addresses'], 1);
    final done = await join('r-1');
    expect(of(_stays), [('kept', true), ('other', false)]);
    expect(of(_goes), [('same', false)]);
    await joinings.separate(ws, joiningId: done.id, requestId: 's-1');
    expect(of(_goes), [('same', false), ('other', true)]);
  });

  test('a draft of a quote that was discarded since keeps the two together', () async {
    draftQuote();
    final id = quotes.of(ws).firstWhere((q) => q.subjectId == _goes).id;
    final done = await join('r-1');
    await quotes.discardDraft(ws, id);
    await expectLater(
      joinings.separate(ws, joiningId: done.id, requestId: 's-1'),
      throwsA(isA<Refusal>().having((e) => recordJoinRefusalOf(e)?.used, 'used', ['customer_quotes'])),
    );
  });

  test('a quote that was sent or accepted stops the record that goes, and not the one that stays', () async {
    for (final status in const [QuoteStatus.sent, QuoteStatus.accepted]) {
      final buyer = quotes.of(ws).firstWhere((q) => q.status == status).subjectId;
      final seen = await joinings.preview(ws, one: _stays, other: buyer);
      expect(seen.oneStays.refused, contains('quote_open'), reason: status.name);
      expect(seen.otherStays.refused, isNot(contains('quote_open')), reason: status.name);
    }
  });
}
