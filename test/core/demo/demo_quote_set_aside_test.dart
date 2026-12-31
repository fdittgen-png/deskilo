// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo sets an accepted quote aside as the server does: refused while something made from it stands, the unfinished
// invoice deleted only when that was said, the first reason kept.
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/data/money/demo_standalone_invoice_commands.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_space_quote_keepers.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/quote_kept_by.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The refusal that names [by].
Matcher _keptBy(QuoteKeptBy by) => throwsA(isA<QuoteRefusal>().having((r) => r.kept, 'kept', by));

void main() {
  const home = demoFirstSpaceId;
  late DemoFixture fixture;
  late ProviderContainer container;
  late FakeCustomerQuoteRepository quotes;

  setUp(() async {
    fixture = DemoFixture.build();
    container = ProviderContainer(overrides: demoOverrides(fixture))..listen(currentWorkspaceProvider, (_, _) {});
    await container.read(currentWorkspaceProvider.future);
    quotes = container.read(customerQuoteRepositoryProvider) as FakeCustomerQuoteRepository;
    // the orders and the quotes of a space know each other once the orders are there
    await container.read(customerOrderRepositoryProvider).orders(home);
  });
  tearDown(() => container.dispose());

  Future<void> aside(String id, {String reason = 'No longer wanted', bool drop = false}) =>
      quotes.setAside(home, id, reason: reason, dropDrafts: drop);

  /// An accepted quote of the reference business from which nothing was made.
  Future<CustomerQuote> free() async {
    final day = fixture.seededAt;
    final before = (await quotes.quotes(home)).firstWhere((q) => q.status == QuoteStatus.accepted);
    quotes.seedSent(
      home,
      subjectId: before.subjectId,
      lines: [for (final l in before.shown!.lines) if (!l.suppliesGoods) l, before.shown!.lines.first].take(1).toList(),
      issuedOn: day,
      validUntil: day.add(const Duration(days: 30)),
    );
    final index = quotes.of(home).length - 1;
    quotes.seedAccepted(home, index, decidedOn: day);
    return quotes.quote(home, quotes.seededId(home, index));
  }

  test('a free quote is set aside: it says when and why, keeps the first reason and makes no order', () async {
    final q = await free();
    expect(q.canBeSetAside, isTrue);
    await expectLater(
      aside(q.id, reason: '  '),
      throwsA(isA<QuoteRefusal>().having((r) => r.missing, 'missing', ['reason'])),
    );
    await aside(q.id, reason: ' The customer moved away ');
    await aside(q.id, reason: 'Another reason');
    final after = await quotes.quote(home, q.id);
    expect(after.status, QuoteStatus.cancelled);
    expect(after.setAside!.reason, 'The customer moved away');
    expect(after.canBeSetAside, isFalse);
    expect(after.decision!.accepted, isTrue, reason: 'what the customer answered stays');
    expect(quotes.forOrder(home, q.id), isNull);
  });

  test('an order stands in the way until it is cancelled', () async {
    final orders = container.read(customerOrderRepositoryProvider);
    final q = await free();
    final made = await orders.fromQuote(home, q.id);
    await expectLater(aside(q.id, drop: true), _keptBy(QuoteKeptBy.order));
    final order = await orders.orderById(home, made.orderId);
    if (order.draft case final draft?) {
      await orders.confirm(home, made.orderId, revision: draft.revision, version: draft.draftVersion);
    }
    await orders.cancel(home, made.orderId, reason: 'No longer wanted');
    await aside(q.id);
    expect((await quotes.quote(home, q.id)).setAside, isNotNull);
  });

  test('a deposit stands in the way and is named', () async {
    final q = (await quotes.quotes(home)).singleWhere((q) => q.deposit != null);
    await expectLater(
      aside(q.id),
      throwsA(isA<QuoteRefusal>().having((r) => r.kept, 'kept', isIn([QuoteKeptBy.deposit, QuoteKeptBy.order]))),
    );
  });

  test('an unfinished invoice stays with a refusal and goes only when that was said', () async {
    final drafts = (quotes.invoicing! as DemoStandaloneInvoiceCommands).drafts;
    final q = await free();
    final before = drafts.length;
    await quotes.prepareConversion(home, q.id, serviceDate: fixture.seededAt, dueOn: fixture.seededAt);
    expect(drafts, hasLength(before + 1));
    await expectLater(aside(q.id), _keptBy(QuoteKeptBy.draft));
    expect(drafts, hasLength(before + 1), reason: 'a refusal deletes nothing');
    await aside(q.id, drop: true);
    expect(drafts, hasLength(before));
  });

  test('an invoice stands in the way', () async {
    final q = await free();
    final prep = await quotes.prepareConversion(home, q.id, serviceDate: fixture.seededAt, dueOn: fixture.seededAt);
    await quotes.convert(home, q.id, draftRevision: prep.draftRevision, requestId: 'r-1', reviewedDigest: prep.reviewDigest);
    await expectLater(aside(q.id, drop: true), _keptBy(QuoteKeptBy.invoice));
  });

  test('goods, a service and the order of the linked business are asked for where they are kept', () async {
    final q = await free();
    expect(await demoQuoteKeptElsewhere(fixture, DemoSpaceKey.home, q.id), isNull);
    for (final by in [QuoteKeptBy.delivery, QuoteKeptBy.service, QuoteKeptBy.partnerOrder]) {
      quotes.keptElsewhere = (_, _) async => QuoteRefusal(QuoteRefusalKind.kept, kept: by);
      await expectLater(aside(q.id), _keptBy(by));
    }
  });
}
