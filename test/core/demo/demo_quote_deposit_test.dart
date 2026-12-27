// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The deposit of a quote in the Demo comes out as the server's does: the three examples to the cent, the same refusals,
// and what the final invoice takes off.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/data/quotes/demo_quote_deposits.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// A frozen line of [gross] cents at [percent], as a document in force keeps it.
Map<String, Object?> _frozen(num percent, int gross, {String supply = 'general', String? sells}) => {
  'vat_percent': percent,
  'vat_category': 'S',
  'commercial': {
    'line_id': 'l-$percent',
    'supply': supply,
    'sells': ?sells,
    'amounts': {'gross_minor': '$gross'},
  },
};

void main() {
  const london = demoLondonSpaceId;
  const home = demoFirstSpaceId;
  late DemoFixture fixture;
  late ProviderContainer container;
  late FakeCustomerQuoteRepository quotes;
  final service = DateTime(2030);

  setUp(() async {
    fixture = DemoFixture.build();
    container = ProviderContainer(overrides: demoOverrides(fixture))..listen(currentWorkspaceProvider, (_, _) {});
    await container.read(currentWorkspaceProvider.future);
    quotes = container.read(customerQuoteRepositoryProvider) as FakeCustomerQuoteRepository;
  });
  tearDown(() => container.dispose());

  /// The accepted quote with a deposit that the reference business starts with.
  Future<CustomerQuote> seeded() async => (await quotes.quotes(home)).singleWhere((q) => q.deposit != null);

  test('the deposit is shared over the rates to the cent, the missing cent to the largest remainder', () {
    final two = [_frozen(20, 12000), _frozen(5.5, 10550)];
    expect(demoDepositSplit([_frozen(20, 373680)], const [], 112104).map((p) => p.cents), [112104]);
    expect(demoDepositSplit(two, const [], 6765).map((p) => p.cents), [3600, 3165]);
    // 33 % of 225.50 is 74.415, rounded half up to 74.42
    expect(demoDepositSplit(two, const [], 7442).map((p) => p.cents), [3960, 3482]);
  });

  test('a part of the deposit says goods or service where its lines were answered and agree', () {
    List<String?> said(List<Map<String, Object?>> lines) => [for (final p in demoDepositSplit(lines, const [], 5000)) p.sells];
    final goods = _frozen(20, 12000, sells: 'goods');
    expect(said([goods, _frozen(20, 6000, sells: 'goods')]), ['goods']);
    expect(said([goods, _frozen(20, 6000, sells: 'service')]), [null]);
    expect(said([goods, _frozen(20, 6000)]), [null]);
    expect(said([_frozen(20, 12000, supply: 'property')]), [null], reason: 'nobody was asked');
  });

  test('two rates: the deposit and the rest have the VAT of the example at each rate', () async {
    final money = fixture.space(DemoSpaceKey.london).money;
    money.vatRates = [...money.vatRates, const VatRate(id: 'uk-vat-55', label: 'Reduced', percent: 5.5)];
    final commands = money.standaloneInvoiceCommands;
    StandaloneLine line(String id, String price, String rate, {bool gross = false}) => StandaloneLine(
      lineId: id,
      description: 'Work',
      quantity: '1',
      unitCode: 'unit',
      unitLabel: 'unit',
      unEceCode: 'C62',
      unitPrice: price,
      grossPrice: gross,
      vatRateId: rate,
    );
    Future<StandaloneSaved> save(List<StandaloneLine> lines) => commands.saveDraft(
      workspaceId: london,
      draft: StandaloneDraft(subjectMemberId: 'uk-member-1', serviceDate: commands.today, dueOn: service, lines: lines),
    );
    final whole = [line('a', '100.00', 'uk-vat-20'), line('b', '100.00', 'uk-vat-55')];
    for (final (amount, deposit, rest) in const [
      (6765, [(3000, 600), (3000, 165)], [(7000, 1400), (7000, 385)]),
      (7442, [(3300, 660), (3300, 182)], [(6700, 1340), (6700, 368)]),
    ]) {
      final full = await save(whole);
      final frozen = commands.build(london, full.draftId).preview!['lines']! as List<Map<String, Object?>>;
      final parts = demoDepositSplit(frozen, whole, amount);
      final asked = await save([
        for (final p in parts) line('d${p.rateId}-$amount', (p.cents / 100).toStringAsFixed(2), p.rateId!, gross: true),
      ]);
      final book = commands.deposits..askedFor[asked.draftId] = [for (final p in parts) p.kind];
      final lines = commands.build(london, asked.draftId).preview!['lines']! as List<Map<String, Object?>>;
      final issued = await commands.issue(
        workspaceId: london,
        draftId: asked.draftId,
        revision: asked.revision,
        requestId: 'deposit-$amount',
      );
      final invoice = money.invoices.firstWhere((i) => i.id == issued.invoiceId);
      expect([for (final v in invoice.vatTotals) (v.netCents, v.vatCents)], deposit);
      expect(invoice.isDepositInvoice, isTrue);
      book
        ..asked.add((quoteId: 'q-$amount', orderId: null, paymentId: null, invoiceId: issued.invoiceId, percent: null, amountCents: amount, askedOn: service, lines: lines))
        ..finalOf[full.draftId] = 'q-$amount';
      await money.invoiceCommands.matchInvoice(
        invoiceId: issued.invoiceId,
        paymentLedgerId: money.seedPayment('uk-member-1', amount),
        resolution: MatchResolution.exact,
      );
      final previewed = await commands.preview(workspaceId: london, draftId: full.draftId, revision: full.revision);
      expect(previewed.missing, isEmpty);
      expect([for (final v in previewed.vatTotals) (v.netCents, v.vatCents)], rest);
      expect(previewed.totalCents, 22550 - amount);
    }
  });

  test('the seeded quote says its paid deposit, and the rest is invoiced less it', () async {
    final q = await seeded();
    final d = q.deposit!;
    expect((d.netCents, d.vatCents, d.amountCents, d.percent), (93420, 18684, 112104, 30));
    expect((d.state, d.dueCents, d.paidOn != null), (QuoteDepositState.paid, 0, true));

    final rest = await quotes.prepareConversion(home, q.id, serviceDate: service, dueOn: service);
    expect(rest.missing, isEmpty);
    expect((rest.contextChanged, rest.wouldBeTotalCents), (false, 261576));
    expect(rest.deducted.single.amountCents, -112104);
    expect(rest.deducted.single.label, 'Less deposit invoice no. ${d.number}');
    expect((rest.vatTotals.single.netCents, rest.vatTotals.single.vatCents), (217980, 43596));

    final made = await quotes.convert(home, q.id, draftRevision: rest.draftRevision, requestId: 'rest');
    final money = fixture.space(DemoSpaceKey.home).money;
    final commands = money.standaloneInvoiceCommands;
    final invoice = money.invoices.firstWhere((i) => i.id == made.invoiceId);

    // the deposit it takes off is neither credited nor marked void, and is given back only with its line
    final refusedCredit = throwsA(
      isA<PostgrestException>()
          .having((e) => e.code, 'code', DkCode.dki01)
          .having((e) => e.details, 'details', 'deposit_deducted:${made.number}'),
    );
    Future<StandaloneIssued> credit(String id, List<String> lineIds, String request) => commands.issueCreditNote(
      workspaceId: home,
      invoiceId: id,
      requestId: request,
      lines: [for (final l in lineIds) (lineId: l, quantity: '1')],
    );
    final deposit = money.invoices.firstWhere((i) => i.id == d.invoiceId);
    await expectLater(credit(deposit.id, [deposit.lines.single.commercialLineId!], 'c1'), refusedCredit);
    await expectLater(
      money.invoiceCommands.voidInvoice(deposit.id),
      throwsA(isA<PostgrestException>().having((e) => '${e.details}', 'details', contains('deposit_deducted'))),
    );
    final ids = [for (final l in invoice.lines) l.commercialLineId!];
    await expectLater(
      credit(invoice.id, [ids.first], 'c2'),
      throwsA(isA<PostgrestException>().having((e) => e.details, 'details', 'deposit_line')),
    );
    await credit(invoice.id, ids, 'c3');
    expect(commands.deposits.deductedBy(deposit.id), isNull);
  });

  test('refused in the order of the server: a deposit that stands, then what may not be asked, then an unpaid one', () async {
    final q = await seeded();
    final money = fixture.space(DemoSpaceKey.home).money;
    final commands = money.standaloneInvoiceCommands;
    Future<void> ask(DepositAsk ask) => quotes.deposits.prepare(home, q.id, ask: ask, dueOn: service);
    Matcher refused(QuoteDepositRefusalKind kind) => throwsA(isA<QuoteDepositRefusal>().having((r) => r.kind, 'kind', kind));
    await expectLater(
      ask(const DepositShare(0)),
      throwsA(isA<QuoteRefusal>().having((r) => r.kind, 'kind', QuoteRefusalKind.state)),
    );

    // given back whole, the quote may have a new one
    final deposit = money.invoices.firstWhere((i) => i.id == q.deposit!.invoiceId);
    await commands.issueCreditNote(
      workspaceId: home,
      invoiceId: deposit.id,
      requestId: 'back',
      lines: [(lineId: deposit.lines.single.commercialLineId!, quantity: '1')],
    );
    expect((await quotes.quote(home, q.id)).deposit, isNull);
    await expectLater(ask(const DepositShare(100)), refused(QuoteDepositRefusalKind.share));
    await expectLater(ask(const DepositAmount(373680)), refused(QuoteDepositRefusalKind.amount));

    final again = await quotes.deposits.prepare(home, q.id, ask: const DepositAmount(50000), dueOn: service);
    final issued = await quotes.deposits.issue(home, q.id, draftRevision: again.draftRevision, requestId: 'again');
    final same = await quotes.deposits.issue(home, q.id, draftRevision: again.draftRevision, requestId: 'again');
    expect((same.invoiceId, same.replayed), (issued.invoiceId, true));
    expect((await quotes.quote(home, q.id)).deposit!.state, QuoteDepositState.unpaid);
    final rest = await quotes.prepareConversion(home, q.id, serviceDate: service, dueOn: service);
    expect(rest.missing, ['deposit_unpaid']);
  });

  test('a business in a country without a deposit invoice is refused before anything else', () async {
    // the freelancer's business is in Germany
    final abroad = fixture.stores.at(DemoSpaceKey.freelancer).customerQuotes;
    final accepted = (await abroad.quotes(demoFreelancerSpaceId)).firstWhere((q) => q.status == QuoteStatus.accepted);
    await expectLater(
      abroad.deposits.prepare(demoFreelancerSpaceId, accepted.id, ask: const DepositShare(30), dueOn: service),
      throwsA(isA<QuoteDepositRefusal>().having((r) => r.kind, 'kind', QuoteDepositRefusalKind.country)),
    );
  });

  group('quotes shared by several widget tests, each with a clock of its own, answer', () {
    final shared = FakeCustomerQuoteRepository(clock: () => service)..onFirstRead = () async {};
    for (final which in ['the first', 'the next']) {
      testWidgets(which, timeout: const Timeout(Duration(seconds: 20)), (tester) async {
        expect(await shared.quotes(home), isEmpty);
      });
    }
  });
}
