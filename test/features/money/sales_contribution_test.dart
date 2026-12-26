// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The closed line "Estimated contribution" of a quote's and an order's page. Closed it holds no figure and nothing was
// asked; opened it says what the document is estimated to earn, or what has no cost. Whoever may not see costs finds no
// line, a failure is told with a way to try again, and an older server leaves the page as it was.
import 'dart:convert';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/features/money/data/supabase_sales_contribution_reader.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/sales_contribution.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/sales_contribution_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException, SupabaseClient;

import '../../helpers/demo_journey.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

const _cups = StandaloneLine(
  description: 'Tea cup', quantity: '12', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '45',
  supply: 'goods', itemId: 'cup');
const _service = StandaloneLine(
  description: 'Engraving', quantity: '1', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '60');

/// A part of the server's answer.
Map<String, Object?> _part(String from, String quantity, int each, int cost) =>
    {'from': from, 'quantity': quantity, 'unit_cost': '$each', 'cost_cents': cost};

/// The server's answer for 12 at 45.00 with four on hand at 22.00 and eight to buy at 25.00.
Map<String, Object?> _answer([Map<String, Object?> over = const {}, Map<String, Object?> line = const {}]) => {
  'currency': 'EUR',
  'net_cents': 54000,
  'complete': true,
  'cost_cents': 28800,
  'contribution_cents': 25200,
  'percent': '46.7',
  'lines': [
    {
      'line_id': 'l-1',
      'description': 'Tea cup',
      'net_cents': 54000,
      'unit': 'piece',
      'parts': [_part('stock', '4', 2200, 8800), _part('supplier', '8', 2500, 20000)],
      'without_cost': '0',
      'reason': null,
      ...line,
    },
  ],
  ...over,
};

/// The same with two cups nobody recorded a cost of.
Map<String, Object?> get _incomplete => _answer(
  {'complete': false, 'cost_cents': 23800, 'contribution_cents': null, 'percent': null},
  {
    'parts': [_part('stock', '4', 2200, 8800), _part('supplier', '6', 2500, 15000)],
    'without_cost': '2',
    'reason': 'none',
  },
);

/// Answers what the test says and counts who asked for what.
class _Reader implements SalesContributionReader {
  Map<String, Object?>? answer = _answer();
  bool fails = false;
  final asked = <(SalesContributionSource, String)>[];

  @override
  Future<SalesContribution?> contribution(String workspaceId, SalesContributionSource source, String id) async {
    asked.add((source, id));
    if (fails) throw StateError('no answer');
    return SalesContribution.read(answer);
  }
}

/// Lets the reads and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester, [int times = 8]) async {
  for (var i = 0; i < times; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens a draft [source] of [lines] at [width] for someone holding [rights], answered by [reader].
Future<void> _open(
  WidgetTester tester,
  _Reader reader, {
  required double width,
  SalesContributionSource source = SalesContributionSource.quote,
  List<StandaloneLine> lines = const [_cups],
  Set<WorkspacePermission> rights = const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances},
}) async {
  tester.view.physicalSize = Size(width, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final orders = FakeCustomerOrderRepository(clock: () => DateTime(2026, 12, 20, 9));
  final quotes = FakeCustomerQuoteRepository(clock: () => DateTime(2026, 12, 20, 9));
  var id = '';
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold()),
      GoRoute(path: '/quote', builder: (_, _) => CustomerQuoteScreen(quoteId: id)),
      GoRoute(path: '/order', builder: (_, _) => CustomerOrderScreen(orderId: id)),
    ],
  );
  await pumpApp(
    tester,
    null,
    router: router,
    overrides: [
      ...standardTestOverrides(),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      customerQuoteRepositoryProvider.overrideWithValue(quotes),
      salesContributionReaderProvider.overrideWithValue(reader),
      billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()),
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue(rights),
      enabledFeaturesSyncProvider.overrideWithValue({
        WorkspaceFeature.standaloneInvoicing,
        WorkspaceFeature.billingCustomers,
        WorkspaceFeature.customerQuotes,
        WorkspaceFeature.salesOrders,
        WorkspaceFeature.stockManagement,
      }),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final workspace = container.listen(currentWorkspaceProvider, (_, _) {});
  await _settle(tester);
  final workspaceId = workspace.read().value!.id;
  if (source == SalesContributionSource.quote) {
    id = (await quotes.saveDraft(workspaceId, input: QuoteDraftInput(subjectId: 'c-1', lines: lines))).quoteId;
  } else {
    id = (await orders.saveDraft(workspaceId, input: OrderDraftInput(subjectId: 'c-1', lines: lines))).orderId;
  }
  router.go('/${source.name}');
  await _settle(tester);
}

final _line = find.byKey(const ValueKey('sales-contribution'));

/// Opens or closes the line.
Future<void> _tap(WidgetTester tester) async {
  await tester.tap(find.text(_en.salesContributionTitle));
  await _settle(tester);
}

/// The text [words] inside the line.
Finder _says(Pattern words) => find.descendant(of: _line, matching: find.textContaining(words));

/// A client whose server answers every call with [body] at [status]; the calls land in [sent].
SupabaseClient _server(Object? body, {int status = 200, List<Object?>? sent}) => SupabaseClient(
  'http://localhost',
  'key',
  httpClient: MockClient((request) async {
    sent?.add(jsonDecode(request.body));
    return http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'}, request: request);
  }),
);

void main() {
  for (final width in [390.0, 1440.0]) {
    for (final source in SalesContributionSource.values) {
      testWidgets('at ${width.toInt()} the ${source.name} holds no figure while closed; opened it says the estimate', (tester) async {
        final reader = _Reader();
        await _open(tester, reader, width: width, source: source);
        expect(find.descendant(of: _line, matching: find.text(_en.salesContributionNote)), findsOneWidget);
        expect(reader.asked, isEmpty);
        expect(_says('€'), findsNothing);

        await _tap(tester);
        expect(reader.asked.single.$1, source);
        expect(_says('€252.00, 46.7'), findsOneWidget);
        expect(_says('Net sale €540.00'), findsOneWidget);
        expect(_says('On hand: 4 at €22.00 = €88.00'), findsOneWidget);
        expect(_says('To buy: 8 at €25.00 = €200.00'), findsOneWidget);

        // the next visit finds it closed again
        final router = GoRouter.of(tester.element(_line))..go('/');
        await _settle(tester);
        router.go('/${source.name}');
        await _settle(tester);
        expect(_line, findsOneWidget);
        expect(_says('€'), findsNothing);
        await _tap(tester);
        expect(_says('€252.00, 46.7'), findsOneWidget);

        // closing lets the figures go, and opening asks for them again
        await _tap(tester);
        expect(_says('€'), findsNothing);
        await _tap(tester);
        expect(reader.asked, hasLength(3));
      });
    }

    testWidgets('at ${width.toInt()} goods without a cost are named: no sum and no percentage', (tester) async {
      await _open(tester, _Reader()..answer = _incomplete, width: width);
      await _tap(tester);
      expect(_says('Not complete: no cost is recorded for 2 pieces of Tea cup.'), findsOneWidget);
      expect(_says('To buy: 6 at €25.00 = €150.00'), findsOneWidget);
      expect(_says('%'), findsNothing);
      expect(_says('€252.00'), findsNothing);
    });

    testWidgets('at ${width.toInt()} whoever may not see costs finds no line, and nothing is asked', (tester) async {
      final reader = _Reader();
      await _open(tester, reader, width: width, rights: const {WorkspacePermission.issueInvoices, WorkspacePermission.viewStock});
      expect(find.textContaining('Tea cup'), findsWidgets);
      expect(_line, findsNothing);
      expect(find.text(_en.salesContributionTitle), findsNothing);
      expect(reader.asked, isEmpty);
    });

    testWidgets('at ${width.toInt()} a failure is told, and Try again reads it', (tester) async {
      final reader = _Reader()..fails = true;
      await _open(tester, reader, width: width);
      await _tap(tester);
      expect(find.descendant(of: _line, matching: find.byKey(const ValueKey('read-failure'))), findsOneWidget);
      expect(_says('€'), findsNothing);
      reader.fails = false;
      await tester.tap(find.byKey(const ValueKey('sales-contribution-retry')));
      await _settle(tester);
      expect(_says('€252.00, 46.7'), findsOneWidget);
    });
  }

  testWidgets('a service beside the goods is listed without a cost, a document without goods has no line', (tester) async {
    final answer = _answer({'net_cents': 60000, 'complete': false, 'contribution_cents': null, 'percent': null});
    (answer['lines']! as List).add({
      'line_id': 'l-2', 'description': 'Engraving', 'net_cents': 6000, 'unit': 'piece', 'parts': <Object?>[],
      'without_cost': null, 'reason': 'none'});
    await _open(tester, _Reader()..answer = answer, width: 390, lines: const [_cups, _service]);
    await _tap(tester);
    expect(_says('Not complete: no cost is recorded for Engraving.'), findsOneWidget);
    expect(_says('No cost recorded'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _open(tester, _Reader(), width: 390, lines: const [_service]);
    expect(_line, findsNothing);
  });

  testWidgets('a server that does not know the question leaves no line', (tester) async {
    await _open(tester, _Reader()..answer = null, width: 390);
    await _tap(tester);
    expect(_line, findsNothing);
  });

  test('the server is asked by the kind of the document; an older one says nothing, a refusal is thrown', () async {
    final sent = <Object?>[];
    final read = await SupabaseSalesContributionReader(_server(_answer(), sent: sent))
        .contribution('ws', SalesContributionSource.order, 'o-1');
    expect(sent.single, {'p_workspace_id': 'ws', 'p_source_kind': 'order', 'p_source_id': 'o-1'});
    expect((read!.contributionCents, read.percent, read.lines.single.parts.first.unitCents), (25200, 46.7, 2200));
    final older = _server({'code': PgCode.pgrstFunctionNotFound, 'message': 'no such function'}, status: 404);
    expect(await SupabaseSalesContributionReader(older).contribution('ws', SalesContributionSource.quote, 'q-1'), isNull);
    final refused = _server({'code': DkCode.dkn01, 'message': 'not allowed'}, status: 400);
    await expectLater(
      SupabaseSalesContributionReader(refused).contribution('ws', SalesContributionSource.quote, 'q-1'),
      throwsA(isA<PostgrestException>()),
    );
  });

  testWidgets('in the Demo the order for Atelier Lumi says its estimate from the Demo’s own stock and articles', (tester) async {
    tester.view.physicalSize = const Size(1440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final journey = DemoJourney.start();
    addTearDown(journey.dispose);
    journey.root
        .read(pendingDemoLinkProvider.notifier)
        .hold(DemoLink.parse({'space': 'pezenas', 'persona': journey.persona.name, 'to': '/reserve'}));
    await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
    await _settle(tester, 25);
    final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    final orders = (await tester.runAsync(() => container.read(customerOrderRepositoryProvider).orders('ws-1')))!.orders;
    final lumi = orders.firstWhere((o) => o.subjectId == 'demo-customer-lumi' && o.status == OrderStatus.confirmed);
    container.read(routerProvider).go('/money/orders/${lumi.id}');
    await _settle(tester, 25);
    expect(_says('€'), findsNothing);
    await tester.ensureVisible(find.text(_en.salesContributionTitle));
    await _tap(tester);
    await _settle(tester, 25);
    // 40 kg at 28.00, on the shelf and from the supplier at 16.50 alike
    expect(_says('€460.00, 41.1'), findsOneWidget);
    expect(_says('Net sale €1,120.00'), findsOneWidget);
    expect(_says(RegExp('^To buy: .* at €16.50 = ')), findsOneWidget);
  });
}
