// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A rate of VAT edited in the Demo between the deposit of a quote and its final invoice: the invoice keeps the rate of
// the part that was paid, or says that the rate is why it cannot be made, as the server does.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/documents/deposit_wording.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _home = demoFirstSpaceId;
final _day = DateTime(2030);

/// Makes every rate of [money] that stands at [from] percent one of [to], as the visitor does on the page of the rates.
Future<void> _edit(DemoMoney money, String workspaceId, double from, double to) async =>
    money.taxReporting.setVatRates(workspaceId, [
      for (final r in await money.taxReporting.fetchVatRates(workspaceId)) if (r.percent == from) r.copyWith(percent: to) else r,
    ]);

/// Each line of [invoice] by its part in the deposit, with its rate and its amounts.
List<(DepositRole?, double, int, int)> _said(Iterable<InvoiceLine> lines) => [
  for (final l in lines) (l.deposit?.role, l.vatPercent, l.exactFacts!.amounts.netMinor, l.amountCents),
];

void main() {
  late DemoFixture fixture;
  late ProviderContainer container;
  late FakeCustomerQuoteRepository quotes;
  late CustomerQuote quote;
  late DemoMoney money;

  setUp(() async {
    fixture = DemoFixture.build();
    container = ProviderContainer(overrides: demoOverrides(fixture))..listen(currentWorkspaceProvider, (_, _) {});
    await container.read(currentWorkspaceProvider.future);
    quotes = container.read(customerQuoteRepositoryProvider) as FakeCustomerQuoteRepository;
    quote = (await quotes.quotes(_home)).singleWhere((q) => q.deposit != null);
    money = fixture.space(DemoSpaceKey.home).money;
  });
  tearDown(() => container.dispose());

  /// The final invoice of the seeded quote, checked before it is made.
  Future<QuoteConversionPrep> check() => quotes.prepareConversion(_home, quote.id, serviceDate: _day, dueOn: _day);

  test('the paid part keeps its rate: 1,121.04 at 20 % leaves the 22 % and comes back at 20 %', () async {
    expect(quote.deposit!.amountCents, 112104);
    await _edit(money, _home, 20, 22);
    final rest = await check();
    expect(rest.missing, isEmpty);
    // the price is one without VAT: 934.20 leaves the new rate, and its old VAT comes back
    const pair = [
      (DepositRole.rateOff, 22.0, -93420, -113972),
      (DepositRole.ratePaid, 20.0, 93420, 112104),
      (DepositRole.deducted, 20.0, -93420, -112104),
    ];
    expect(_said(rest.lines.where((l) => l.deposit != null)), pair);
    expect([for (final v in rest.vatTotals) if (v.grossCents != 0) (v.percent, v.netCents)], [(22.0, 217980)]);

    final made = await quotes.convert(
      _home,
      quote.id,
      draftRevision: rest.draftRevision,
      requestId: 'rest',
      reviewedDigest: rest.reviewDigest,
    );
    final invoice = money.invoices.firstWhere((i) => i.id == made.invoiceId);
    expect(_said(invoice.lines.where((l) => l.deposit != null)), pair);
    expect(invoice.totalCents, rest.wouldBeTotalCents);

    // its credit note takes the three lines or none of them
    final commands = money.standaloneInvoiceCommands;
    final ids = [for (final l in invoice.lines) l.commercialLineId!];
    Future<void> credit(Iterable<String> lines, String request) => commands.issueCreditNote(
      workspaceId: _home,
      invoiceId: invoice.id,
      requestId: request,
      lines: [for (final id in lines) (lineId: id, quantity: '1')],
    );
    final deposit = [for (final l in invoice.lines) if (l.deposit != null) l.commercialLineId!];
    await expectLater(credit(ids.where((id) => id != deposit.first), 'without-one'), throwsA(isA<Exception>()));
    await credit(ids, 'whole');
  });

  test('where the new rate applies to the whole sale the deposit goes off with its own VAT, without a pair', () async {
    // the rule of Germany, here for the country of the Demo's business
    final installed = ActiveTaxReference.current;
    addTearDown(() => ActiveTaxReference.install(installed));
    final rows = (jsonDecode(File('assets/instance/tax_reference.json').readAsStringSync()) as List).cast<Map<String, Object?>>();
    ActiveTaxReference.install(TaxReferenceSet.parse([
      for (final r in rows)
        if (r['country'] == 'FR' && r['key'] == 'quote_deposit_rate_kept') {...r, 'key': 'quote_deposit_new_rate_whole'} else r,
    ]));
    await _edit(money, _home, 20, 22);
    final rest = await check();
    expect(rest.missing, isEmpty);
    expect(_said(rest.lines.where((l) => l.deposit != null)), [(DepositRole.deducted, 20.0, -93420, -112104)]);
    expect([for (final v in rest.vatTotals) (v.percent, v.netCents)], [(22.0, 311400), (20.0, -93420)]);
  });

  test('a deposit paid after the rate was edited: France refuses the invoice and says that the rate is why', () async {
    final commands = money.standaloneInvoiceCommands;
    final before = money.invoices.firstWhere((i) => i.id == quote.deposit!.invoiceId);
    await commands.issueCreditNote(
      workspaceId: _home,
      invoiceId: before.id,
      requestId: 'given-back',
      lines: [for (final l in before.lines) (lineId: l.commercialLineId!, quantity: '1')],
    );
    final asked = await quotes.deposits.prepare(_home, quote.id, ask: const DepositAmount(50000), dueOn: _day);
    await quotes.deposits.issue(_home, quote.id, draftRevision: asked.draftRevision, requestId: 'again');
    final deposit = (await quotes.quote(_home, quote.id)).deposit!;
    Future<void> pay(int cents, MatchResolution resolution) => money.invoiceCommands.matchInvoice(
      invoiceId: deposit.invoiceId,
      paymentLedgerId: money.seedPayment('demo-customer-lumi', cents),
      resolution: resolution,
      note: resolution == MatchResolution.exact ? '' : 'first part',
    );
    // the first part came in before the change, the second after it
    await pay(20000, MatchResolution.underAccepted);
    await _edit(money, _home, 20, 22);
    await pay(30000, MatchResolution.exact);
    final rest = await check();
    expect((rest.missing.join(), rest.depositRateChanged), ('deposit_exceeds', true));
  });

  test('two deposits at two rates: only the one of before the change has its pair', () async {
    final london = fixture.space(DemoSpaceKey.london).money;
    final commands = london.standaloneInvoiceCommands;
    StandaloneLine line(String price, {bool gross = false}) => StandaloneLine(
      lineId: 'l-$price-$gross',
      description: 'Work',
      quantity: '1',
      unitCode: 'unit',
      unitLabel: 'unit',
      unEceCode: 'C62',
      unitPrice: price,
      grossPrice: gross,
      vatRateId: 'uk-vat-20',
    );
    Future<StandaloneSaved> save(StandaloneLine line) => commands.saveDraft(
      workspaceId: demoLondonSpaceId,
      draft: StandaloneDraft(subjectMemberId: 'uk-member-1', serviceDate: commands.today, dueOn: _day, lines: [line]),
    );

    /// Asks [cents] and pays them once [between] was done.
    Future<void> deposit(int cents, {Future<void> Function()? between}) async {
      final asked = await save(line((cents / 100).toStringAsFixed(2), gross: true));
      commands.deposits.askedFor[asked.draftId] = ['service'];
      final lines = commands.build(demoLondonSpaceId, asked.draftId).preview!['lines']! as List<Map<String, Object?>>;
      final issued = await commands.issue(
        workspaceId: demoLondonSpaceId,
        draftId: asked.draftId,
        revision: asked.revision,
        requestId: 'deposit-$cents',
      );
      commands.deposits.asked.add((quoteId: 'q', orderId: null, paymentId: null, invoiceId: issued.invoiceId, percent: null, amountCents: cents, askedOn: _day, lines: lines));
      await between?.call();
      await london.invoiceCommands.matchInvoice(
        invoiceId: issued.invoiceId,
        paymentLedgerId: london.seedPayment('uk-member-1', cents),
        resolution: MatchResolution.exact,
      );
    }

    final whole = await save(line('1000.00'));
    commands.deposits.finalOf[whole.draftId] = 'q';
    // the United Kingdom reckons with the day of the invoice, so a payment after the change changes nothing
    await deposit(12000, between: () => _edit(london, demoLondonSpaceId, 20, 25));
    await deposit(25000);
    final rest = await commands.preview(workspaceId: demoLondonSpaceId, draftId: whole.draftId, revision: whole.revision);
    expect(rest.missing, isEmpty);
    expect(_said(rest.lines), [
      (null, 25.0, 100000, 125000),
      (DepositRole.rateOff, 25.0, -10000, -12500),
      (DepositRole.ratePaid, 20.0, 10000, 12000),
      (DepositRole.deducted, 20.0, -10000, -12000),
      (DepositRole.deducted, 25.0, -20000, -25000),
    ]);
  });

  test('the words of the pair are the ones of the server in five languages', () async {
    final sql = await File('supabase/schema/functions/deposit_rate_label.sql').readAsString();
    final words = jsonDecode(RegExp(r"'(\{\x22en\x22.*?\}\})'::jsonb", dotAll: true).firstMatch(sql)![1]!.replaceAll("''", "'")) as Map;
    expect(words.keys, unorderedEquals(['en', 'de', 'es', 'fr', 'it']));
    for (final MapEntry(key: language, value: said) in words.entries) {
      for (final (role, key) in const [(DepositRole.rateOff, 'rate_off'), (DepositRole.ratePaid, 'rate_paid')]) {
        expect(
          depositRateLabel(role, DateTime(2026, 12, 3), 5.5, language: '$language'),
          ((said as Map)[key] as String)
              .replaceFirst('{day}', language == 'de' ? '03.12.2026' : '03/12/2026')
              .replaceFirst('{percent}', language == 'en' ? '5.5' : '5,5'),
        );
      }
    }
  });
}
