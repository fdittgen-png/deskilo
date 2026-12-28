// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 / #4855 -- a Demo space's customer quotes for the session, frozen as its issuer freezes them: a line takes
// the category its buyer decides (a billing customer of the space, the business's switch for EU businesses), the
// same one the space's invoices take, and every quote is invoiced through the space's own money (#4880).
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatTreatment;

import 'data/fake_billing_customers.dart';
import 'data/fake_customer_quotes.dart';
import 'data/money/demo_document_numbering.dart';
import 'demo_fixture.dart';
import 'demo_space_ids.dart';
import 'demo_spaces.dart';
import 'seed/demo_customer_quote_seed.dart';
import 'seed/demo_freelancer_seed.dart';
import 'seed/demo_goods_abroad_seed.dart' show seedDemoGoodsAbroadQuote;
import 'seed/demo_quote_deposit_seed.dart';

/// Whether the space [key] starts with a quote that was sent. A sent quote never becomes a draft again, so this answers for
/// the whole session without opening the quotes.
bool demoSeedsSentQuote(DemoSpaceKey key) => key == DemoSpaceKey.home || key == DemoSpaceKey.freelancer;

/// The quotes of the space [key] of [fixture], whose buyers [billing] holds.
FakeCustomerQuoteRepository demoSpaceQuotes(
  DemoFixture fixture,
  DemoSpaceKey key,
  FakeBillingCustomerRepository billing,
) {
  final commands = fixture.space(key).money.standaloneInvoiceCommands;
  final tax = commands.tax
    ..customerOf ??= (workspaceId, subjectId) => switch (billing
        .of(workspaceId)
        .where((p) => p.subjectId == subjectId)
        .firstOrNull) {
      final p? => (country: p.draft.countryCode, capacity: p.capacity ?? 'unknown', treatment: VatTreatment.auto),
      null => null,
    };
  final categoryOf = tax.categoryOf;
  // #4996 -- numbered from the space's own quotation series, as its series page previews it
  final money = fixture.space(key).money;
  String draw(String journal) => demoDrawNumber(money, journal);
  return switch (key) {
    // with one more, whose deposit is paid, and a draft for goods that go abroad
    DemoSpaceKey.home => seedDemoGoodsAbroadQuote(seedDepositQuote(
      seedDemoCustomerQuotes(
        demoFirstSpaceId,
        now: fixture.seededAt,
        vatCategoryOf: categoryOf,
        drawNumber: draw,
      ),
      money,
      demoFirstSpaceId,
      fixture.seededAt,
    ), billing, fixture.seededAt),
    // #4168 — the freelancer's accepted quote; its conversion issues the real
    // invoice into the business's own money.
    DemoSpaceKey.freelancer => seedFreelancerQuotes(fixture.seededAt, commands, drawNumber: draw),
    _ => FakeCustomerQuoteRepository(clock: () => fixture.seededAt, drawNumber: draw),
  }
    ..vatCategoryOf = categoryOf
    ..invoicing ??= commands;
}
