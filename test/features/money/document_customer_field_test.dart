// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one customer field of the invoice, the quote and the order: customers
// first, then members, a search in a long list, "New customer" last, and under
// it the buyer with address and VAT number. No row is blank, and a read that
// failed is said, never shown as "no customers".
import 'package:deskilo/core/backend/open_requests.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/core/time/business_day_providers.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_editor_screen.dart';
import 'package:deskilo/features/money/presentation/standalone/document_customer_field.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_invoice_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/real_async.dart';

/// The Demo keeps timers running: a few frames are all a tap needs.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder key(String k) => find.byKey(ValueKey(k));

void main() {
  late ProviderContainer container;
  late String plume;

  /// A draft kept for "Atelier Plume", as a project leaves one.
  late StandaloneSaved basis;

  /// Opens the page [of] builds for "Atelier Plume" just added; its subject id is [plume].
  Future<void> open(
    WidgetTester tester,
    Widget Function(String plume) of, {
    Size size = const Size(1440, 900),
    double textScale = 1,
    List<Override> extra = const [],
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.runAsync(() async {
      container = ProviderContainer(overrides: [
        ...demoOverrides(DemoFixture.build()),
        dayBoundarySchedulerProvider.overrideWithValue(const PinnedDayBoundaries()),
        ...extra,
      ])..listen(currentWorkspaceProvider, (_, _) {});
      final workspace = await container.read(currentWorkspaceProvider.future);
      plume = await container.read(billingCustomerRepositoryProvider).create(
        workspace!.id,
        const BillingPartyDraft(
          company: 'Atelier Plume',
          street: '4 rue des Lilas',
          postalCode: '34000',
          city: 'Montpellier',
          countryCode: 'FR',
          vatId: 'FR12345678901',
        ),
        requestId: 'plume',
      );
      await container.read(workspaceMembersProvider.future);
      final kept = await container.read(standaloneIssuanceProvider).check(
        workspaceId: workspace.id,
        draft: StandaloneDraft(
          subjectMemberId: plume,
          serviceDate: DateTime.utc(2026, 5, 13),
          dueOn: DateTime.utc(2026, 5, 23),
          lines: const [
            StandaloneLine(description: 'Consulting', quantity: '1', unitCode: 'hour', unitLabel: 'hour', unitPrice: '80'),
          ],
        ),
        first: FirstSave((draft) => draft.content),
      );
      if (kept case CommandDone(:final value)) basis = value.basis;
      await container.read(memberNamesProvider.future);
    });
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => of(plume))]),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
      ),
    ));
    await settle(tester);
    await settle(tester);
  }

  Finder inside(String k, String text) => find.descendant(of: key(k), matching: find.textContaining(text));

  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(key('customer-pick-search'), text);
    await settle(tester);
  }

  /// Writes one line and checks the invoice; the buyer of the checked invoice is in sight.
  Future<void> check(WidgetTester tester) async {
    final page = find.descendant(of: find.byType(StandaloneInvoiceScreen), matching: find.byType(Scrollable)).first;
    Future<void> show(String k) async {
      await tester.scrollUntilVisible(key(k), 150, scrollable: page);
      await settle(tester);
    }

    for (final (field, text) in [('description', 'Consulting'), ('quantity', '1'), ('price', '80')]) {
      await show('standalone-line-0-$field');
      await tester.enterText(key('standalone-line-0-$field'), text);
      await settle(tester);
    }
    await show('standalone-check');
    await tester.tap(key('standalone-check'));
    await settle(tester);
    await tester.drag(page, const Offset(0, 400));
    await settle(tester);
    await show('standalone-preview-buyer-name');
  }

  final pages = <String, Widget>{
    'standalone': const StandaloneInvoiceScreen(),
    'quote': const CustomerQuoteEditorScreen(quoteId: 'new'),
    'order': const CustomerOrderEditorScreen(orderId: 'new'),
  };
  for (final MapEntry(key: prefix, value: page) in pages.entries) {
    for (final width in [390.0, 768.0, 1440.0]) {
      testWidgets('$prefix at $width: found by search, chosen, named with address and VAT number', (tester) async {
        await open(tester, (_) => page, size: Size(width, 900), textScale: 1.3);
        expect(tester.getSize(key('$prefix-customer')).height, greaterThanOrEqualTo(48));
        await tester.tap(key('$prefix-customer'));
        await settle(tester);
        final last = tester.getRect(key('customer-pick-new'));
        expect(last.height, greaterThanOrEqualTo(48));
        expect(last.bottom, lessThanOrEqualTo(900), reason: 'the last row is in sight');
        await search(tester, 'plume');
        expect(find.text('Members'), findsNothing);
        await tester.tap(key('customer-pick-$plume'));
        await settle(tester);
        expect(inside('$prefix-customer', 'Atelier Plume'), findsOneWidget);
        expect(inside('$prefix-buyer-name', 'Atelier Plume'), findsNothing, reason: 'the key is the text itself');
        expect(tester.widget<Text>(key('$prefix-buyer-name')).data, 'Atelier Plume');
        expect(tester.widget<Text>(key('$prefix-buyer-address')).data, contains('4 rue des Lilas'));
        expect(tester.widget<Text>(key('$prefix-buyer-vat')).data, contains('FR12345678901'));
        expect(tester.getSize(key('$prefix-buyer-change')).height, greaterThanOrEqualTo(48));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('customers come first, then the members under their heading', (tester) async {
    await open(tester, (_) => pages['standalone']!, size: const Size(1440, 4000));
    await tester.tap(key('standalone-customer'));
    await settle(tester);
    expect(find.byType(DocumentCustomerList), findsOneWidget);
    final customers = tester.getTopLeft(find.text('Customers')).dy;
    final members = tester.getTopLeft(find.text('Members')).dy;
    final row = tester.getTopLeft(key('customer-pick-$plume')).dy;
    expect(customers < row && row < members, isTrue);
  });

  testWidgets('a customer made from the list comes back chosen', (tester) async {
    await open(tester, (_) => pages['standalone']!);
    await tester.tap(key('standalone-customer'));
    await settle(tester);
    await tester.tap(key('customer-pick-new'));
    await settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Company').first, 'Maison Neuve');
    await tester.ensureVisible(key('billing-customer-save'));
    await tester.tap(key('billing-customer-save'));
    await untilRealAndPumped(
      tester,
      () => inside('standalone-customer', 'Maison Neuve').evaluate().isNotEmpty,
      what: 'the new customer in the field',
    );
    await settle(tester);
    expect(inside('standalone-customer', 'Maison Neuve'), findsOneWidget);
  });

  testWidgets('a project draft shows its preset customer in the field, the list and the check', (tester) async {
    await open(
      tester,
      (plume) => StandaloneInvoiceScreen(projectDraft: {
        'draft_id': basis.draftId, 'revision': basis.revision, 'lines': [for (final line in basis.lines) line.toWire()], 'customer': plume,
        'day': '2026-12-22', 'due': null, 'reference': '', 'order': '',
      }),
    );
    expect(inside('standalone-customer', 'Atelier Plume'), findsOneWidget);
    await tester.tap(key('standalone-customer'));
    await settle(tester);
    await search(tester, 'plume');
    expect(inside('customer-pick-$plume', 'Atelier Plume'), findsOneWidget);
    await tester.tap(key('customer-pick-$plume'));
    await settle(tester);
    await check(tester);
    expect(tester.widget<Text>(key('standalone-preview-buyer-name')).data, 'Atelier Plume');
  });

  testWidgets('a failed read is said with a way to ask again', (tester) async {
    await open(tester, (_) => pages['quote']!, extra: [
      billingCustomersWithOneTimeProvider.overrideWith((ref, _) async => throw StateError('no answer')),
    ]);
    expect(key('read-failure'), findsOneWidget);
    expect(key('quote-no-customers'), findsNothing);
  });

  testWidgets('a customer without a name is listed as one, and choosing it opens its record', (tester) async {
    await open(tester, (_) => pages['quote']!, extra: [
      billingCustomersWithOneTimeProvider.overrideWith(
        (ref, _) async => const [BillingParty(subjectId: 'nameless', revision: 1, draft: BillingPartyDraft())],
      ),
    ]);
    await tester.tap(key('quote-customer'));
    await settle(tester);
    expect(inside('customer-pick-nameless', 'Customer without a name'), findsOneWidget);
    await tester.tap(key('customer-pick-nameless'));
    await settle(tester);
    expect(key('billing-customer-payment-method'), findsOneWidget, reason: 'the record, where the name is entered');
  });

  testWidgets('without the right: no error, no customer name, no "New customer"', (tester) async {
    await open(tester, (_) => pages['standalone']!, extra: [billingCustomersReadableProvider.overrideWithValue(false)]);
    expect(key('read-failure'), findsNothing);
    await tester.tap(key('standalone-customer'));
    await settle(tester);
    expect(find.text('Atelier Plume'), findsNothing);
    expect(key('customer-pick-new'), findsNothing);
  });

  /// Every text on the page, the typed ones too.
  String everything(WidgetTester tester) => [
    for (final t in tester.widgetList<RichText>(find.byType(RichText))) t.text.toPlainText(),
    for (final t in tester.widgetList<EditableText>(find.byType(EditableText))) t.controller.text,
  ].join('\n');

  testWidgets('while recording, nothing real stands in the list, the field, the buyer or the check', (tester) async {
    await open(tester, (_) => pages['standalone']!, extra: [recordingPrivacyProvider.overrideWithValue(true)]);
    void nothingReal(String where) {
      for (final real in ['Plume', 'Montpellier', 'rue des Lilas', 'FR12345678901']) {
        expect(everything(tester), isNot(contains(real)), reason: '$real in $where');
      }
    }

    await tester.tap(key('standalone-customer'));
    await settle(tester);
    await search(tester, recordingName(plume, 'x'));
    expect(key('customer-pick-$plume'), findsOneWidget);
    expect(inside('customer-pick-$plume', recordingTown(plume, 'x')), findsWidgets, reason: 'the invented town');
    nothingReal('the list');
    await search(tester, 'Montpellier');
    expect(key('customer-pick-$plume'), findsNothing);
    await search(tester, recordingName(plume, 'x'));
    await tester.tap(key('customer-pick-$plume'));
    await settle(tester);
    nothingReal('the field and the buyer');
    await check(tester);
    nothingReal('the check');
  });

  testWidgets('leaving the list after a search asks nothing', (tester) async {
    await open(tester, (_) => pages['quote']!);
    await tester.tap(key('quote-customer'));
    await settle(tester);
    await search(tester, 'plume');
    await tester.tapAt(const Offset(5, 5));
    await settle(tester);
    expect(key('customer-pick-search'), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('the town stands in the list and finds the customer', (tester) async {
    await open(tester, (_) => pages['standalone']!);
    await tester.tap(key('standalone-customer'));
    await settle(tester);
    await search(tester, 'montpel');
    expect(inside('customer-pick-$plume', 'Montpellier'), findsOneWidget);
  });
}
