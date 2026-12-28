// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The check of a period and the page of a VAT return list the payments on orders without a document, over the app's own
// repositories and a server that answers their calls: the reason of each, the way to its order, the deposit invoice where it
// can be made now, and the question before a return is filed without them.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/data/supabase_customer_order_repository.dart';
import 'package:deskilo/features/money/data/supabase_order_payments_left_out.dart';
import 'package:deskilo/features/money/domain/vat_return_documents.dart';
import 'package:deskilo/features/money/presentation/screens/vat_return_page.dart';
import 'package:deskilo/features/money/presentation/widgets/period_check_panel.dart';
import 'package:deskilo/features/money/presentation/widgets/vat_left_out_section.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/order_payments_left_out_providers.dart';
import 'package:deskilo/features/money/providers/period_check_providers.dart';
import 'package:deskilo/features/money/providers/till_sales_left_out_providers.dart';
import 'package:deskilo/features/money/providers/vat_declaration_providers.dart';
import 'package:deskilo/features/workspace/domain/site.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/order_deposit_server.dart';
import 'period_check_answers.dart';
import 'purchase_tax_kit.dart';

/// The prepared return of May 2026.
final _may = VatDeclaration(
  id: 'd1',
  workspaceId: 'ws-1',
  periodStart: DateTime(2026, 5),
  periodEnd: DateTime(2026, 5, 31),
  status: 'prepared',
  lines: const [],
  totalNetCents: 0,
  totalVatCents: 0,
  currency: 'EUR',
  invoiceCount: 0,
  createdAt: DateTime.utc(2026, 6, 2),
);

/// The till sold nothing.
class _NoTill implements TillSalesLeftOutReader {
  @override
  Future<List<TillSalesLeftOut>> read(TillSalesPeriod period) async => const [];
}

/// One payment of 300.00 as the server lists it.
Map<String, Object?> _paid(String id, String reason, {Object? missing, bool earlier = false}) => {
  'order_id': 'o-$id',
  'order_reference': 'SO-$id',
  'payment_id': id,
  'customer': 'Atelier Lumi',
  'day': earlier ? '2026-03-04' : '2026-05-04',
  'amount_cents': 30000,
  'currency': 'EUR',
  'reason': reason,
  'missing': missing,
  'earlier': earlier,
};

Finder _key(String key) => find.byKey(ValueKey(key));

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Taps [key], brought into view first.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.tap(_key(key));
  await _settle(tester);
}

void main() {
  late OrderDepositServer server;
  late List<Map<String, Object?>> listed;
  late ScriptedPeriodCheck checks;
  setUp(() {
    server = OrderDepositServer();
    listed = [];
    server.answers['order_payments_left_out_v1'] = (_) => (200, listed);
    checks = ScriptedPeriodCheck([periodAnswer(), periodAnswer()]);
  });

  /// Shows [home] for a person with [permissions] in a business with or without sales [orders].
  Future<void> show(
    WidgetTester tester,
    Widget home, {
    Set<WorkspacePermission> permissions = const {WorkspacePermission.viewFinances, WorkspacePermission.issueInvoices},
    bool orders = true,
    double width = 1440,
    Locale locale = const Locale('en'),
  }) async {
    tester.view
      ..physicalSize = Size(width, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => home),
        GoRoute(path: '/money/orders/:id', builder: (_, state) => Scaffold(body: Text('order ${state.pathParameters['id']}'))),
      ],
    );
    addTearDown(router.dispose);
    final purchases = purchasesWithoutDocument();
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          ...purchaseTaxOverrides(purchases, purchases.taxes),
          orderPaymentsLeftOutReaderProvider.overrideWithValue(SupabaseOrderPaymentsLeftOut(server.client)),
          customerOrderRepositoryProvider.overrideWithValue(SupabaseCustomerOrderRepository(server.client)),
          invoicingBusinessProvider.overrideWithValue((
            id: 'ws-1',
            currency: 'EUR',
            country: 'FR',
            dayOf: (d) => DateTime(d.year, d.month, d.day),
          )),
          clockProvider.overrideWithValue(FixedClock(DateTime(2026, 6, 10))),
          enabledFeaturesSyncProvider.overrideWithValue({if (orders) WorkspaceFeature.salesOrders}),
          enabledFeatureKeysProvider.overrideWithValue({accountingBookKey, if (orders) 'salesOrders'}),
          myPermissionsProvider.overrideWithValue(permissions),
          vatReturnBoxesProvider.overrideWith((ref, id) async => (declaration: _may, boxes: const <VatBoxDocuments>[])),
          sitesProvider.overrideWith((ref) async => const [Site(id: 's1', workspaceId: 'ws-1', name: 'Studio', isDefault: true)]),
          periodCheckReaderProvider.overrideWithValue(checks),
          tillSalesLeftOutReaderProvider.overrideWithValue(_NoTill()),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await _settle(tester);
  }

  /// Opens the page of the return of May, or runs the check of May.
  Future<void> open(
    WidgetTester tester, {
    required bool theReturn,
    Set<WorkspacePermission> permissions = const {WorkspacePermission.viewFinances, WorkspacePermission.issueInvoices},
    bool orders = true,
    double width = 1440,
    Locale locale = const Locale('en'),
  }) async {
    await show(
      tester,
      theReturn
          ? const VatReturnPage(declarationId: 'd1')
          : const Scaffold(body: SingleChildScrollView(child: PeriodCheckPanel(workspaceId: 'ws-1'))),
      permissions: permissions,
      orders: orders,
      width: width,
      locale: locale,
    );
    if (!theReturn) await _tap(tester, 'period-check-run');
  }

  for (final theReturn in const [true, false]) {
    group(theReturn ? 'the page of the return' : 'the check of the period', () {
      testWidgets('lists each payment with its reason, and offers the invoice only where it can be made', (tester) async {
        listed = [
          _paid('1', 'not_made', earlier: true),
          _paid('2', 'missing', missing: ['buyer_address']),
          _paid('3', 'country'),
          _paid('4', 'switched_off'),
          _paid('5', 'part_used'),
          _paid('6', 'a_newer_word'),
        ];
        await open(tester, theReturn: theReturn);
        expect(server.sent('order_payments_left_out_v1').single, {
          'p_workspace_id': 'ws-1',
          'p_start': '2026-05-01',
          'p_end': '2026-05-31',
        });
        final first = tester.widget<Text>(_key('order-payment-left-out-1')).data!;
        expect(first, allOf(contains('SO-1'), contains('Atelier Lumi'), contains('2026'), contains('300.00')));
        expect(find.textContaining('may already stand in an earlier return'), findsOneWidget);
        expect(find.textContaining('300.00 received. The deposit invoice is not made yet, because this is missing:'), findsOneWidget);
        expect(find.textContaining('makes no deposit invoice in your country'), findsOneWidget);
        expect(find.textContaining('Standalone invoices are switched off'), findsOneWidget);
        expect(find.textContaining('went to another invoice'), findsOneWidget);
        expect(find.text('No document states it.'), findsOneWidget);
        for (final id in ['1', '2']) {
          expect(_key('order-payment-left-out-make-$id'), findsOneWidget);
        }
        for (final id in ['3', '4', '5', '6']) {
          expect(_key('order-payment-left-out-make-$id'), findsNothing);
          expect(_key('order-payment-left-out-open-$id'), findsOneWidget);
        }
      });

      testWidgets('makes the deposit invoice and reads the list and what stands around it again', (tester) async {
        listed = [_paid('1', 'not_made')];
        server.answers['make_order_deposit_v1'] = (_) {
          listed = [];
          return (200, {'state': 'made', 'invoice_id': 'i-1'});
        };
        await open(tester, theReturn: theReturn);
        await _tap(tester, 'order-payment-left-out-make-1');
        expect(server.sent('make_order_deposit_v1').single, {
          'p_workspace_id': 'ws-1',
          'p_order_id': 'o-1',
          'p_payment_id': '1',
        });
        expect(_key('order-payments-left-out'), findsNothing);
        if (!theReturn) expect(_key('period-check-unchanged'), findsOneWidget, reason: 'the check itself ran a second time');
      });

      testWidgets('says what is missing, and a refusal beside its payment', (tester) async {
        listed = [_paid('1', 'not_made')];
        server.answers['make_order_deposit_v1'] = (_) {
          listed = [_paid('1', 'missing', missing: ['buyer_address'])];
          return (200, {'state': 'missing', 'missing': ['buyer_address']});
        };
        await open(tester, theReturn: theReturn);
        await _tap(tester, 'order-payment-left-out-make-1');
        expect(find.textContaining('because this is missing:'), findsOneWidget);
        server.answers['make_order_deposit_v1'] = (_) => refusal(DkCode.dkq03);
        await _tap(tester, 'order-payment-left-out-make-1');
        expect(_key('order-payment-left-out-refused'), findsOneWidget);
        server.answers['make_order_deposit_v1'] = (_) => lostAnswer();
        await _tap(tester, 'order-payment-left-out-make-1');
        expect(find.textContaining('it is not known whether this was done'), findsOneWidget);
        expect(_key('order-payment-left-out-make-1'), findsOneWidget, reason: 'the server makes it once, so it can be asked again');
      });

      testWidgets('leads to the order', (tester) async {
        listed = [_paid('1', 'country')];
        await open(tester, theReturn: theReturn);
        await _tap(tester, 'order-payment-left-out-open-1');
        expect(find.text('order o-1'), findsOneWidget);
      });

      testWidgets('shows who may only read the payment without the button', (tester) async {
        listed = [_paid('1', 'not_made')];
        await open(tester, theReturn: theReturn, permissions: const {WorkspacePermission.viewFinances});
        expect(_key('order-payment-left-out-1'), findsOneWidget);
        expect(_key('order-payment-left-out-open-1'), findsOneWidget);
        expect(_key('order-payment-left-out-make-1'), findsNothing);
      });

      testWidgets('offers no way where the business has no page of orders', (tester) async {
        listed = [_paid('1', 'not_made')];
        await open(tester, theReturn: theReturn, orders: false);
        expect(_key('order-payment-left-out-1'), findsOneWidget);
        expect(_key('order-payment-left-out-open-1'), findsNothing);
        expect(_key('order-payment-left-out-make-1'), findsNothing);
      });

      testWidgets('says nothing without a payment', (tester) async {
        await open(tester, theReturn: theReturn);
        expect(_key('order-payments-left-out'), findsNothing);
        expect(_key('order-payments-left-out-unread'), findsNothing);
      });

      testWidgets('says that the list was not read, and reads it again', (tester) async {
        server.answers['order_payments_left_out_v1'] = (_) => (500, {'message': 'no'});
        await open(tester, theReturn: theReturn);
        expect(_key('order-payments-left-out-unread'), findsOneWidget);
        listed = [_paid('1', 'country')];
        server.answers['order_payments_left_out_v1'] = (_) => (200, listed);
        await _tap(tester, 'order-payments-left-out-retry');
        expect(_key('order-payment-left-out-1'), findsOneWidget);
      });

      for (final width in [390.0, 768.0, 1440.0]) {
        testWidgets('fits at ${width.toInt()} in German', (tester) async {
          listed = [
            _paid('1', 'not_made', earlier: true),
            _paid('2', 'missing', missing: ['buyer_address', 'seller_legal_id']),
            _paid('3', 'country'),
          ];
          await open(tester, theReturn: theReturn, width: width, locale: const Locale('de'));
          expect(tester.takeException(), isNull);
          expect(find.text('Zahlungen zu Aufträgen ohne Beleg'), findsOneWidget);
        });
      }
    });
  }

  group('before a return is filed', () {
    /// Asks whether the return of May may be filed; answers what was decided.
    Future<List<bool>> ask(WidgetTester tester) async {
      final decided = <bool>[];
      await show(
        tester,
        Scaffold(
          body: Consumer(
            builder: (context, ref, _) => TextButton(
              key: const ValueKey('file'),
              onPressed: () async =>
                  decided.add(await VatFilingQuestion(ref).mayFile(context, 'ws-1', DateTime(2026, 5), DateTime(2026, 5, 31))),
              child: const Text('file'),
            ),
          ),
        ),
      );
      await _tap(tester, 'file');
      return decided;
    }

    testWidgets('it asks while payments have no document', (tester) async {
      listed = [_paid('1', 'country'), _paid('2', 'not_made', earlier: true)];
      final decided = await ask(tester);
      expect(find.textContaining('2 payments on orders have no document: €600.00'), findsOneWidget);
      await _tap(tester, 'vat-file-anyway-cancel');
      expect(decided, [false]);
      await _tap(tester, 'file');
      await _tap(tester, 'vat-file-anyway-confirm');
      expect(decided, [false, true]);
    });

    testWidgets('it asks while nobody could read whether there are any', (tester) async {
      server.answers['order_payments_left_out_v1'] = (_) => (500, {'message': 'no'});
      await ask(tester);
      expect(find.text('Whether payments on orders have no document could not be read.'), findsOneWidget);
    });

    testWidgets('it asks nothing without one', (tester) async {
      expect(await ask(tester), [true]);
    });
  });
}
