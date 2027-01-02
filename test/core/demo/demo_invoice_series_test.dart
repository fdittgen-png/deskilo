// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4880 -- every Demo path that issues an invoice takes its number from the ONE series the series page shows: the
// seeds leave no hole and no next number that already exists (#4859), saving a series never moves its counter
// (#4869), an invoice made from a quote or an order is drawn from that series, listed and found (#4852), and the
// practice invoices its member under its own series (#4833); the members and payments series follow the space's last
// member and payment (#4859).
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_newcomers_seed.dart';
import 'package:deskilo/core/demo/seed/demo_practice_seed.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/real_async.dart';

void main() {
  late DemoFixture fixture;
  late ProviderContainer container;
  late DemoMoney money;

  setUp(() async {
    fixture = DemoFixture.build();
    container = ProviderContainer(overrides: demoOverrides(fixture))
      ..listen(currentWorkspaceProvider, (_, _) {});
    await container.read(currentWorkspaceProvider.future);
    container.read(activeWorkspaceIdProvider.notifier).activate(demoFirstSpaceId);
    money = fixture.space(DemoSpaceKey.home).money;
    container.read(standaloneInvoiceCommandsProvider); // builds the space's goods, whose seeds issue
    // the goods seeds issue an invoice, its credit note and a second invoice
    await untilReal(
      () async => (await container.read(invoiceQueriesProvider).fetchInvoices(demoFirstSpaceId))
          .where((i) => i.source == 'standalone')
          .length >= 3,
      what: 'the seeded goods invoices',
    );
  });
  tearDown(() => container.dispose());

  /// The space's invoice series, as the series page reads it.
  Future<NumberSequence> invoiceSeries() async =>
      (await money.numbering.fetchNumberSequences(demoFirstSpaceId)).singleWhere((s) => s.journal == 'invoice');

  /// The counters of the documents numbered by the space's invoice series in this period.
  Future<List<int>> issuedCounters() async {
    final series = await invoiceSeries();
    final year = '${money.clock().year}';
    return [
      for (final i in money.invoices)
        if (i.number.contains(year)) ?series.counterOf(i.number),
    ]..sort();
  }

  Future<String> nextInvoiceNumber() =>
      money.numbering.previewDocumentNumber(demoFirstSpaceId, 'invoice');

  test('#4859 the seeded invoices and their credit note leave no hole, and no next number exists already', () async {
    final counters = await issuedCounters();
    expect(counters, [for (var n = 1; n <= counters.length; n++) n], reason: 'one gapless series');
    final next = await nextInvoiceNumber();
    expect(money.invoices.map((i) => i.number), isNot(contains(next)));
    final credit = money.invoices.firstWhere((i) => i.creditOfInvoiceId != null);
    expect(credit.number, startsWith('AV-'), reason: 'the space holds the series its seeded credit note was numbered by');
    final payment = await money.numbering.previewDocumentNumber(demoFirstSpaceId, 'payment');
    expect(money.paymentIntents.map((p) => p.reference), isNot(contains(payment)));
  });

  test('#4859 the members and payments series follow the space\'s last member and payment', () async {
    final series = {for (final s in await money.numbering.fetchNumberSequences(demoFirstSpaceId)) s.journal: s};
    final workspaces = fixture.space(DemoSpaceKey.home).workspaces;
    final members = [workspaces.myMember, ...workspaces.otherMembers];
    final member = series['member']!;
    final numbered = [for (final m in members) ?member.counterOf(m.memberNumber)]..sort();
    expect(numbered, [for (var n = 1; n <= members.length; n++) n], reason: 'each member holds a number, gapless');
    expect(member.nextValue, members.length + 1, reason: 'the next member number follows the last member\'s');
    final payment = series['payment']!;
    final drawn = [
      for (final p in money.paymentIntents) ?payment.counterOf(p.reference),
      for (final e in fixture.events.events)
        if (e.payload['reference'] case final String r) ?payment.counterOf(r),
    ];
    expect(drawn, isNotEmpty);
    expect(payment.nextValue, greaterThan(drawn.reduce((a, b) => a > b ? a : b)),
        reason: 'the next payment number follows every payment the space shows, its notices\' too');
  });

  test('#4860 the month close issues a negative month as a credit note of the credit-note series, never a negative '
      'invoice', () async {
    final now = money.clock();
    final april = DateTime(now.year, now.month - 1);
    final period = yearMonth(april.year, april.month);
    final series = (await money.numbering.fetchNumberSequences(demoFirstSpaceId))
        .singleWhere((s) => s.kind == NumberJournal.creditNote);
    expect(series.prefix, 'AV-', reason: 'the series the seeded credit note AV-…-0001 was numbered by');
    final expected = await money.numbering.previewDocumentNumber(demoFirstSpaceId, NumberJournal.creditNote.wire);
    final nextInvoice = await nextInvoiceNumber();
    final id = await money.invoiceCommands.createInvoice(
      workspaceId: demoFirstSpaceId,
      memberId: demoFaridHaddad,
      period: period,
      kind: InvoiceKind.usage,
    );
    final issued = money.invoices.singleWhere((i) => i.id == id);
    expect(issued.totalCents, -demoReleasedPack.priceCents, reason: 'the pack paid, then released and credited back');
    expect(issued.isCreditNote, isTrue);
    expect(issued.number, expected, reason: 'a negative month is numbered as a credit note');
    expect(issued.number, isNot(startsWith('INV-')));
    expect(await nextInvoiceNumber(), nextInvoice, reason: 'the invoice series lost no number to the credit note');
    expect(money.invoices.where((i) => i.number == issued.number), hasLength(1));
  });

  test('#4869 saving a series changes its format and never moves its counter', () async {
    final before = await invoiceSeries();
    expect(before.nextValue, greaterThan(1));
    await money.numbering.setNumberSequence(demoFirstSpaceId, before.copyWith(prefix: 'FA-', nextValue: 1));
    expect((await invoiceSeries()).nextValue, before.nextValue);
    await money.numbering.setNumberSequence(demoFirstSpaceId, before.copyWith(prefix: 'INV-', nextValue: 1));
    expect(await nextInvoiceNumber(), before.format(before.nextValue, money.clock()));
  });

  test('#4852 an invoice made from a quote and one made from an order take the next numbers of the series, and '
      'both are in the space\'s invoices', () async {
    const id = demoFirstSpaceId;
    final quotes = await container.read(customerQuoteRepositoryProvider).quotes(id);
    final day = fixture.seededAt;
    final due = day.add(const Duration(days: 14));

    final expectedQuote = await nextInvoiceNumber();
    final accepted = quotes.singleWhere((q) => q.status == QuoteStatus.accepted && q.order == null && q.deposit == null);
    final commands = container.read(customerQuoteCommandProvider);
    final prep = await commands.prepareConversion(id, accepted.id, serviceDate: day, dueOn: due);
    final converted = await commands.convert(id, accepted.id,
        draftRevision: (prep as CommandDone<QuoteConversionPrep>).value.draftRevision, requestId: 'quote-1');
    final fromQuote = (converted as CommandDone<QuoteConverted>).value;
    expect(fromQuote.number, expectedQuote);

    final expectedOrder = await nextInvoiceNumber();
    final withOrder = quotes.singleWhere((q) => q.order != null);
    final orders = container.read(customerOrderRepositoryProvider);
    final orderPrep = await orders.prepareInvoice(id, withOrder.order!.id, serviceDate: day, dueOn: due);
    final fromOrder =
        await orders.invoice(id, withOrder.order!.id, draftRevision: orderPrep.draftRevision, requestId: 'order-1');
    expect(fromOrder.number, expectedOrder);

    final listed = await container.read(invoiceQueriesProvider).fetchInvoices(id);
    expect(listed.map((i) => (i.id, i.number)), containsAll([
      (fromQuote.invoiceId, fromQuote.number),
      (fromOrder.invoiceId, fromOrder.number),
    ]));
    final counters = await issuedCounters();
    expect(counters, [for (var n = 1; n <= counters.length; n++) n], reason: 'still one gapless series');
  });

  test('#4833 the practice invoices the client reviewed under its own series, never a test placeholder', () async {
    final practice = fixture.space(DemoSpaceKey.practice).money;
    final now = practice.clock();
    final last = DateTime(now.year, now.month - 1);
    final next = await practice.numbering.previewDocumentNumber(demoPracticeSpaceId, 'invoice');
    expect(next, startsWith('PRACTICE-'), reason: 'the series its 180 seeded invoices were numbered by');
    final invoiceId = await practice.invoiceCommands.createInvoice(
      workspaceId: demoPracticeSpaceId,
      memberId: demoPracticeNewClient, // last month's one invoice to issue: the owner is not her own client
      period: yearMonth(last.year, last.month),
    );
    final issued = practice.invoices.firstWhere((i) => i.id == invoiceId);
    expect(issued.number, next);
    expect(practice.invoices.where((i) => i.number == next), hasLength(1));
    expect(issued.memberName, isNot(anyOf('Flo', 'Ana', '')));
    expect(issued.memberAddress, isNot(contains('Rue Test')));
  });
}
