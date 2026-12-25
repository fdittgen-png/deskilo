// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The editor of a quote with four lines, for the tests that measure where its lines stand and what the keyboard does.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_editor_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/line_price_provider.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/mock_providers.dart';
import 'document_page.dart';

/// Line [i] of the quote, wanted by [day] when it has a day of its own.
StandaloneLine _line(int i, {DateTime? day}) => StandaloneLine(
  description: 'Consulting $i',
  quantity: '2',
  unitCode: 'day',
  unitLabel: 'day',
  unitPrice: '450.00',
  lineNo: '${i}0',
).withRequestedOn(day);

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> settleLines(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The part [part] of line [i].
Finder lineAt(int i, String part) => find.byKey(ValueKey('standalone-line-$i-$part'));

/// Opens a quote of four lines, or of [lines], on a page of [size], read in [locale] at the text [scale]; the first line is
/// wanted by a day of its own when it is [dated]. With [shell] it stands beside the menu of the business, which charges no
/// VAT when it is [untaxed]. [linePrices] answers for the price of what a line sells; null: nothing is configured.
Future<void> openFourLineQuote(
  WidgetTester tester,
  Size size, {
  String locale = 'en',
  double scale = 1,
  bool dated = false,
  bool shell = false,
  bool untaxed = false,
  List<StandaloneLine>? lines,
  LinePriceReader? linePrices,
}) async {
  var now = DateTime(2026, 11, 21);
  final quotes = FakeCustomerQuoteRepository(clock: () => now)..linePrices = linePrices;
  final customers = FakeBillingCustomerRepository();
  await pumpDocumentPage(
    tester,
    path: '/money/quotes/quote-1/edit',
    screen: const CustomerQuoteEditorScreen(quoteId: 'quote-1'),
    size: size,
    locale: locale,
    scale: scale,
    shell: shell,
    untaxed: untaxed,
    overrides: [
      ...standardTestOverrides(),
      customerQuoteRepositoryProvider.overrideWithValue(quotes),
      if (linePrices != null) linePriceReaderProvider.overrideWithValue(linePrices),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue(const {
        WorkspacePermission.issueInvoices,
        WorkspacePermission.viewFinances,
      }),
    ],
  );
  await settleLines(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  now = container.read(clockProvider).now();
  customers.seed(
    workspaceId,
    const BillingParty(
      subjectId: 'c-1',
      revision: 1,
      capacity: 'business',
      draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR'),
    ),
  );
  await quotes.saveDraft(
    workspaceId,
    input: QuoteDraftInput(
      subjectId: 'c-1',
      issuedOn: DateTime(now.year, now.month, now.day),
      validUntil: DateTime(now.year, now.month, now.day + 30),
      lines: lines ?? [for (var i = 1; i <= 4; i++) _line(i, day: dated && i == 1 ? DateTime(now.year, now.month, now.day + 9) : null)],
    ),
  );
  container
    ..invalidate(billingCustomersProvider(workspaceId))
    ..invalidate(customerQuoteProvider((workspaceId: workspaceId, quoteId: 'quote-1')));
  await settleLines(tester);
}
