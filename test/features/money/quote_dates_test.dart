// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The day a quote's customer wants the goods by: read from the quote's header and sent back as the server merges it,
// set and cleared in the editor, where it locks the lines' own days with the reason, kept through a reload and a
// refused save, and carried to the order made from the quote unless it is already past.
import 'dart:convert';

import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/date_field.dart';
import 'package:deskilo/features/money/data/supabase_customer_quote_repository.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart' show CustomerOrder;
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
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
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../helpers/mock_providers.dart';
import '../../helpers/open_line.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

StandaloneLine _line(String description, {DateTime? wanted}) => StandaloneLine(
  description: description,
  quantity: '2',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '10',
  requestedOn: wanted,
);

const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR'),
);

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

typedef _Setup = ({FakeCustomerQuoteRepository quotes, String workspaceId, DateTime today});

/// Opens [screen] on quote-1, a draft [draft] makes for the day the screen reads.
Future<_Setup> _open(
  WidgetTester tester,
  Widget screen,
  QuoteDraftInput Function(DateTime today) draft,
) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  var clockNow = DateTime(2026, 11, 21);
  final quotes = FakeCustomerQuoteRepository(clock: () => clockNow);
  final customers = FakeBillingCustomerRepository();
  await pumpApp(
    tester,
    null,
    router: GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => screen)],
    ),
    overrides: [
      ...standardTestOverrides(),
      customerQuoteRepositoryProvider.overrideWithValue(quotes),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      // these pages are reached with the customers' feature on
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
  final now = container.read(clockProvider).now();
  final today = DateTime(now.year, now.month, now.day);
  clockNow = today;
  customers.seed(workspaceId, _lumi);
  await quotes.saveDraft(workspaceId, input: draft(today));
  container
    ..invalidate(billingCustomersProvider(workspaceId))
    ..invalidate(customerQuoteProvider((workspaceId: workspaceId, quoteId: 'quote-1')));
  await _settle(tester);
  return (quotes: quotes, workspaceId: workspaceId, today: today);
}

Finder get _header => find.byKey(const ValueKey('quote-wanted-by'));

/// The date field of line [index] in the editor.
AppDateField _lineField(WidgetTester tester, int index) =>
    tester.widget<AppDateField>(find.byKey(ValueKey('quote-line-$index-wanted-by-field')));

/// Types [day] in the quote's own day, as the person's format writes it; null empties the field.
Future<void> _typeHeaderDay(WidgetTester tester, DateTime? day) async {
  final locale = appFormatOf(tester.element(_header)).locale;
  await tester.enterText(
    find.descendant(of: _header, matching: find.byType(TextField)),
    day == null ? '' : DateFormat.yMd(locale).format(day),
  );
  await _settle(tester);
}

Future<void> _saveDraft(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('quote-save-draft')));
  await _settle(tester);
}

void main() {
  group('the wire', () {
    /// The parameters save_customer_quote_draft_v1 is called with for [header].
    Future<Map<String, Object?>> sent(QuoteHeader? header) async {
      late Map<String, Object?> params;
      final repository = SupabaseCustomerQuoteRepository(
        SupabaseClient(
          'http://localhost',
          'anon',
          httpClient: MockClient((request) async {
            expect(request.url.path, endsWith('/rpc/save_customer_quote_draft_v1'));
            params = (jsonDecode(request.body) as Map).cast<String, Object?>();
            return http.Response(
              '{"quote_id":"q-1","revision":1,"version":2}',
              200,
              headers: {'content-type': 'application/json'},
              request: request,
            );
          }),
        ),
      );
      await repository.saveDraft(
        'w',
        quoteId: 'q-1',
        expectedVersion: 1,
        input: QuoteDraftInput(subjectId: 'c-1', lines: [_line('Mugs')], header: header),
      );
      return params;
    }

    test('a day is sent as a calendar day, a cleared one as null, and no header at all when the save states none', () async {
      expect((await sent(QuoteHeader(requestedOn: DateTime(2026, 12, 4))))['p_header'], {'requested_on': '2026-12-04'});
      expect((await sent(const QuoteHeader()))['p_header'], {'requested_on': null});
      expect(await sent(null), isNot(contains('p_header')));
    });

    test("a revision's header is read; a server before the header store gives none", () {
      expect(QuoteHeader.fromJson(const {'requested_on': '2026-12-04'}).requestedOn, DateTime(2026, 12, 4));
      expect(QuoteHeader.fromJson(const <String, Object?>{}).requestedOn, isNull);
      expect(QuoteHeader.fromJson(null).requestedOn, isNull);
    });
  });

  group('the order made from the quote', () {
    final on = DateTime(2026, 11, 16);
    final wanted = DateTime(2026, 11, 20);

    /// The order made on [day] from a quote accepted on its date, wanted by [wanted].
    Future<CustomerOrder> orderMadeOn(DateTime day) async {
      var now = on;
      final quotes = FakeCustomerQuoteRepository(clock: () => now);
      final orders = FakeCustomerOrderRepository(clock: () => now)..quoteOf = quotes.forOrder;
      await quotes.saveDraft(
        'w',
        input: QuoteDraftInput(
          subjectId: 'c-1',
          lines: [_line('Mugs'), _line('Aprons')],
          header: QuoteHeader(requestedOn: wanted),
        ),
      );
      await quotes.send('w', 'quote-1', revision: 1, version: 1);
      final amended = await quotes.amend('w', 'quote-1');
      await quotes.send('w', 'quote-1', revision: amended.revision, version: amended.version);
      final sent = (await quotes.quote('w', 'quote-1')).current!;
      expect(sent.header.requestedOn, wanted, reason: 'an amendment keeps the day, and sending freezes it');
      await quotes.recordDecision(
        'w',
        'quote-1',
        QuoteDecisionInput(accepted: true, revision: sent.revision, decidedOn: on, source: 'email'),
      );
      now = day;
      return orders.orderById('w', (await orders.fromQuote('w', 'quote-1')).orderId);
    }

    test('carries the day, on itself and on every line', () async {
      final draft = (await orderMadeOn(on)).draft!;
      expect(draft.requestedOn, wanted);
      expect([for (final l in draft.lines) l.requestedOn], [wanted, wanted]);
    });

    test('takes no day already before its own date', () async {
      final draft = (await orderMadeOn(DateTime(2026, 11, 21))).draft!;
      expect(draft.requestedOn, isNull);
      expect([for (final l in draft.lines) l.requestedOn], [null, null]);
    });
  });

  testWidgets("setting the quote's day locks every line's with the reason, and the day is saved and read again", (
    tester,
  ) async {
    final setup = await _open(
      tester,
      const CustomerQuoteEditorScreen(quoteId: 'quote-1'),
      (_) => QuoteDraftInput(subjectId: 'c-1', lines: [_line('Mugs'), _line('Aprons')]),
    );
    await openLine(tester, 0);
    await openLine(tester, 1);
    expect(_lineField(tester, 0).enabled, isTrue);
    expect(_lineField(tester, 0).helper, isNull);

    final wanted = setup.today.add(const Duration(days: 5));
    await _typeHeaderDay(tester, wanted);
    for (final i in [0, 1]) {
      expect(_lineField(tester, i).enabled, isFalse);
      expect(_lineField(tester, i).value, wanted);
      expect(_lineField(tester, i).helper, _en.quoteLineDateSetByQuote);
    }
    await _saveDraft(tester);
    expect(find.text(_en.quoteDraftSaved), findsOneWidget);
    final saved = (await setup.quotes.quote(setup.workspaceId, 'quote-1')).draft!;
    expect(saved.header.requestedOn, wanted);
    expect([for (final l in saved.lines) l.requestedOn], [wanted, wanted]);
  });

  testWidgets("a stored day opens in the editor; cleared, the lines are open again and the quote has none", (
    tester,
  ) async {
    final setup = await _open(
      tester,
      const CustomerQuoteEditorScreen(quoteId: 'quote-1'),
      (today) => QuoteDraftInput(
        subjectId: 'c-1',
        lines: [_line('Mugs')],
        header: QuoteHeader(requestedOn: today.add(const Duration(days: 5))),
      ),
    );
    final stored = setup.today.add(const Duration(days: 5));
    expect(tester.widget<AppDateField>(_header).value, stored);
    await openLine(tester, 0);
    expect(_lineField(tester, 0).enabled, isFalse);

    await _typeHeaderDay(tester, null);
    expect(_lineField(tester, 0).enabled, isTrue);
    expect(_lineField(tester, 0).value, stored, reason: 'the line keeps the day the quote gave it');
    await _saveDraft(tester);
    final saved = (await setup.quotes.quote(setup.workspaceId, 'quote-1')).draft!;
    expect(saved.header.requestedOn, isNull);
    expect(saved.lines.single.requestedOn, stored);
  });

  testWidgets('a save that changes something else keeps the stored day', (tester) async {
    final setup = await _open(
      tester,
      const CustomerQuoteEditorScreen(quoteId: 'quote-1'),
      (today) => QuoteDraftInput(
        subjectId: 'c-1',
        lines: [_line('Mugs')],
        header: QuoteHeader(requestedOn: today.add(const Duration(days: 5))),
      ),
    );
    await tester.enterText(find.byKey(const ValueKey('quote-notes')), 'Thanks');
    await _saveDraft(tester);
    final saved = (await setup.quotes.quote(setup.workspaceId, 'quote-1')).draft!;
    expect((saved.notes, saved.header.requestedOn), ('Thanks', setup.today.add(const Duration(days: 5))));
  });

  testWidgets("a refused day is named and stays as entered, and the line's own day is not lost to it", (tester) async {
    final setup = await _open(
      tester,
      const CustomerQuoteEditorScreen(quoteId: 'quote-1'),
      (today) => QuoteDraftInput(
        subjectId: 'c-1',
        lines: [_line('Mugs', wanted: today.add(const Duration(days: 3)))],
      ),
    );
    final early = setup.today.subtract(const Duration(days: 2));
    await _typeHeaderDay(tester, early);
    await _saveDraft(tester);
    final said = tester.widget<Text>(find.byKey(const ValueKey('quote-said'))).data;
    expect(said, contains(_en.orderFieldRequestedOn));
    expect(tester.widget<AppDateField>(_header).value, early);
    expect((await setup.quotes.quote(setup.workspaceId, 'quote-1')).draft!.header.requestedOn, isNull);

    await _typeHeaderDay(tester, null);
    expect(_lineField(tester, 0).value, setup.today.add(const Duration(days: 3)));
  });

  testWidgets("the quote's page says the day it is wanted by", (tester) async {
    await _open(
      tester,
      const CustomerQuoteScreen(quoteId: 'quote-1'),
      (today) => QuoteDraftInput(
        subjectId: 'c-1',
        lines: [_line('Mugs')],
        header: QuoteHeader(requestedOn: today.add(const Duration(days: 5))),
      ),
    );
    expect(_header, findsOneWidget);
  });
}
