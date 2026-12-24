// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A quote half written is saved, opened again with what is missing said at its field, completed and sent. The lines are
// typed with the numbers 20 and 10, so the place the server names is the stored one, not the typed one.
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
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A line numbered [no] whose price is [price]; empty is left out.
StandaloneLine _line(String description, String no, String price) => StandaloneLine(
  description: description,
  quantity: '2',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: price,
  lineNo: no,
);

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Taps the control [key].
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

void main() {
  final l10n = AppLocalizationsEn();
  final price = find.byKey(const ValueKey('standalone-line-1-price'));
  String said(WidgetTester tester) => tester.widget<Text>(find.byKey(const ValueKey('quote-said'))).data!;

  for (final width in const [390.0, 1440.0]) {
    testWidgets('a quote is saved unfinished, completed and sent at $width px', (tester) async {
      tester.view
        ..physicalSize = Size(width, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var now = DateTime(2026, 11, 21);
      final quotes = FakeCustomerQuoteRepository(clock: () => now);
      final customers = FakeBillingCustomerRepository();
      await pumpApp(
        tester,
        null,
        router: GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const CustomerQuoteEditorScreen(quoteId: 'quote-1')),
            GoRoute(path: '/money/quotes/:id', builder: (_, _) => const Scaffold(body: Text('the quote'))),
          ],
        ),
        overrides: [
          ...standardTestOverrides(),
          customerQuoteRepositoryProvider.overrideWithValue(quotes),
          billingCustomerRepositoryProvider.overrideWithValue(customers),
          billingCustomersReadableProvider.overrideWithValue(true),
          myPermissionsProvider.overrideWithValue(const {
            WorkspacePermission.issueInvoices,
            WorkspacePermission.viewFinances,
          }),
        ],
      );
      await _settle(tester);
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
          lines: [_line('Apron', '20', ''), _line('Mug', '10', '8')],
        ),
      );
      container
        ..invalidate(billingCustomersProvider(workspaceId))
        ..invalidate(customerQuoteProvider((workspaceId: workspaceId, quoteId: 'quote-1')));
      await _settle(tester);
      Future<QuoteRevision> stored() async => (await quotes.quote(workspaceId, 'quote-1')).revisions.last;

      // opened again, the apron is the second line: its price is empty, never 0, and asked for at its field
      expect(tester.widget<EditableText>(find.descendant(of: price, matching: find.byType(EditableText))).controller.text, '');
      expect(find.descendant(of: price, matching: find.text(l10n.lineAskPrice)), findsOneWidget);
      expect(find.text(l10n.lineAskPrice), findsOneWidget, reason: 'the mug has its price');
      expect(find.byKey(const ValueKey('quote-total-open')), findsOneWidget);
      expect(find.byKey(const ValueKey('quote-net-so-far')), findsNothing);

      await _tap(tester, 'quote-save-draft');
      expect(said(tester), l10n.draftSavedMissing('2', l10n.lineAskPrice));
      expect((await stored()).missing, hasLength(1));

      await _tap(tester, 'quote-send-now');
      expect(said(tester), l10n.quoteNotSentMissing('2', l10n.lineAskPrice));
      expect((await stored()).sent, isFalse);

      await _tap(tester, 'quote-show-missing');
      final field = tester.widget<EditableText>(find.descendant(of: price, matching: find.byType(EditableText)));
      expect(field.focusNode.hasFocus, isTrue, reason: 'the message leads to the empty price');

      await tester.enterText(price, '24');
      await _settle(tester);
      expect(find.text(l10n.lineAskPrice), findsNothing);
      expect(find.byKey(const ValueKey('quote-net-so-far')), findsOneWidget);
      await _tap(tester, 'quote-save-draft');
      expect(said(tester), l10n.quoteDraftSaved);
      await _tap(tester, 'quote-send-now');
      expect((await stored()).sent, isTrue);
      expect(find.text('the quote'), findsOneWidget);
    });
  }
}
