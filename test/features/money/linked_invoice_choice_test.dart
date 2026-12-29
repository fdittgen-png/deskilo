// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A customer linked with several businesses: the person issuing is asked which of them the invoice goes to, it goes nowhere
// before that, and what went to one goes to no other. With one link nothing is asked.
import 'dart:convert';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/money/application/linked_delivery_commands.dart';
import 'package:deskilo/features/money/data/supabase_linked_invoice_repository.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page.dart';
import 'package:deskilo/features/money/presentation/widgets/linked_delivery.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../helpers/demo_money.dart';
import '../../helpers/linked_invoices.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _question = 'Which business does it go to?';

/// The two businesses the customer c-1 is linked with.
List<BillingPartyLink> _two() => [linkTo('c-1', 'Bureau Sud'), linkTo('c-1', 'Bureau Nord')];

/// A few frames, for a page whose marks keep turning.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Presses the control under [key], brought into sight first.
Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await _frames(tester);
}

void main() {
  late LinkedServer server;
  setUp(() => server = LinkedServer());

  /// The check step of an invoice for c-1, whose customer has these [links]; its button issues it as inv-1.
  Future<void> openCheck(WidgetTester tester, double width, List<BillingPartyLink> links) async {
    final choice = LinkedDeliveryChoice();
    await pumpApp(
      tester,
      Scaffold(
        body: Consumer(
          builder: (context, ref, _) => Column(
            children: [
              LinkedDeliveryLine(workspaceId: 'ws-1', memberId: 'c-1', choice: choice),
              TextButton(
                key: const ValueKey('issue'),
                onPressed: () => LinkedDeliveryRun(ref, context, choice, 'ws-1').deliver({'c-1': 'inv-1'}),
                child: const Text('Issue'),
              ),
            ],
          ),
        ),
      ),
      size: Size(width, 900),
      overrides: [
        ...standardTestOverrides(),
        linkedInvoiceRepositoryProvider.overrideWithValue(server),
        billingPartyLinksProvider.overrideWith((ref, _) async => links),
      ],
    );
    await _frames(tester);
  }

  /// The page of the invoice [sale] of a customer with these [links].
  Future<void> openInvoice(WidgetTester tester, double width, Invoice sale, List<BillingPartyLink> links) async {
    await pumpApp(
      tester,
      InvoicePage(invoiceId: sale.id),
      size: Size(width, 1400),
      overrides: [
        ...standardTestOverrides(money: DemoMoney()..invoices.add(sale)),
        myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances}),
        linkedInvoiceRepositoryProvider.overrideWithValue(server),
        billingPartyLinksProvider.overrideWith((ref, _) async => links),
      ],
    );
    await _frames(tester);
  }

  for (final width in [390.0, 1440.0]) {
    group('at ${width.toInt()}', () {
      testWidgets('with one link nothing is asked', (tester) async {
        await openCheck(tester, width, [linkTo('c-1', 'Bureau Sud')]);
        expect(find.text(_question), findsNothing);
        expect(find.byType(RadioListTile<String?>), findsNothing);
        expect(find.text('Goes straight to Bureau Sud'), findsOneWidget);
        await _press(tester, 'issue');
        expect(server.sentTo, [(to: 'w-Bureau Sud', ofSeveral: false)]);
      });

      testWidgets('with two the question names each, and the invoice goes to the one chosen', (tester) async {
        await openCheck(tester, width, _two());
        expect(find.text(_question), findsOneWidget);
        final rows = tester.widgetList<RadioListTile<String?>>(find.byType(RadioListTile<String?>));
        expect(rows.map((r) => (r.title! as Text).data), ['Bureau Nord', 'Bureau Sud', 'To none of them']);
        await tester.tap(find.text('Bureau Sud'));
        await _frames(tester);
        await _press(tester, 'issue');
        expect(server.sentTo, [(to: 'w-Bureau Sud', ofSeveral: true)]);
        expect(find.text('Delivered to Bureau Sud'), findsOneWidget);
      });

      testWidgets('without an answer it goes nowhere and says what to do', (tester) async {
        await openCheck(tester, width, _two());
        await _press(tester, 'issue');
        expect(server.asked, isEmpty);
        expect(find.text('Not delivered: choose on the invoice which business it goes to'), findsOneWidget);
        expect(find.text('Send again'), findsNothing);
      });

      testWidgets('to none of them it goes nowhere, and nothing more is said', (tester) async {
        await openCheck(tester, width, _two());
        await tester.tap(find.text('Bureau Sud'));
        await tester.pump();
        await tester.tap(find.text('To none of them'));
        await tester.pump();
        await _press(tester, 'issue');
        expect(server.asked, isEmpty);
        expect(find.textContaining('elivered'), findsNothing);
      });

      for (final (LinkedAnswer answer, words) in [
        (
          (state: LinkedDeliveryState.otherBusiness, business: 'Bureau Nord'),
          'Not delivered: the invoice belongs to Bureau Nord and goes to no other business',
        ),
        ((state: LinkedDeliveryState.ended, business: 'Bureau Nord'), 'Does not go to Bureau Nord: the link has ended. Send it another way, for example as a PDF.'),
        (
          (state: LinkedDeliveryState.choose, business: ''),
          'Not delivered: choose on the invoice which business it goes to',
        ),
      ]) {
        testWidgets('the refusal ${answer.state.name} is said in words', (tester) async {
          server.answers['inv-1'] = [answer];
          await openCheck(tester, width, [linkTo('c-1', 'Bureau Sud')]);
          await _press(tester, 'issue');
          expect(find.text(words), findsOneWidget);
          expect(find.text('Send again'), findsNothing);
        });
      }

      testWidgets('the invoice that went nowhere is sent from its page to the business chosen there', (tester) async {
        await openInvoice(tester, width, soldTo('c-1'), _two());
        expect(find.text('Not delivered'), findsOneWidget);
        expect(find.text('Send to Bureau Nord'), findsOneWidget);
        await _press(tester, 'linked-invoice-send-w-Bureau Sud');
        expect(server.sentTo.single.to, 'w-Bureau Sud');
        expect(find.textContaining('Delivered to Bureau Sud · '), findsOneWidget);
        expect(find.text('Send to Bureau Nord'), findsNothing);
      });

      testWidgets('issued before the links, More offers each business', (tester) async {
        await openInvoice(tester, width, soldTo('c-1', issuedAt: DateTime.utc(2026, 12, 5, 12)), _two());
        await _press(tester, 'invoice-page-more');
        expect(find.text('Send to Bureau Nord'), findsOneWidget);
        await _press(tester, 'invoice-more-linked-send-w-Bureau Sud');
        expect(server.sentTo.single.to, 'w-Bureau Sud');
      });

      testWidgets('delivered to a business linked no more it still says where it went', (tester) async {
        server.delivered['inv-1'] = deliveredTo('Bureau Sud');
        await openInvoice(tester, width, soldTo('c-1'), [linkTo('c-1', 'Bureau Nord')]);
        expect(find.textContaining('Delivered to Bureau Sud · '), findsOneWidget);
        expect(find.textContaining('Bureau Nord'), findsNothing);
      });

      testWidgets('a credit note whose link has ended says with whom', (tester) async {
        server.delivered['inv-0'] = deliveredTo('Bureau Sud');
        await openInvoice(tester, width, soldTo('c-1', credits: 'inv-0'), [linkTo('c-1', 'Bureau Nord')]);
        expect(find.text('Does not go to Bureau Sud: the link has ended. Send it another way, for example as a PDF.'), findsOneWidget);
        expect(find.textContaining('Send to'), findsNothing);
      });
    });
  }

  test('after a lost answer the same business is asked under the same request, another under a new one', () async {
    server.answers['inv-1'] = [StateError('lost'), StateError('lost')];
    final commands = LinkedDeliveryCommands(server);
    for (final to in ['w-a', 'w-a', 'w-b']) {
      await commands.send([commands.parcelOf('inv-1', 'A', businessId: to, ofSeveral: true)]);
    }
    final requests = [for (final a in server.asked) a.$2];
    expect(server.sentTo.map((s) => s.to), ['w-a', 'w-a', 'w-b']);
    expect(requests[1], requests[0]);
    expect(requests[2], isNot(requests[0]));
  });

  test('a credit note goes by the link of the business that has its invoice, or by none', () {
    LinkedWays ways(String? at) => linkedWaysOf(
      'c-1',
      links: confirmedLinks(_two()),
      deliveries: {if (at != null) 'inv-0': deliveredTo(at)},
      credits: 'inv-0',
    );
    expect(ways(null).to, hasLength(2));
    expect((ways('Bureau Sud').to.single.business, ways('Bureau Sud').ended), ('Bureau Sud', ''));
    expect(ways('Agence Numa').to, isEmpty);
    expect(ways('Agence Numa').ended, 'Agence Numa');
  });

  group('asked of the server', () {
    /// The repository over a server that answers [body], or knows no choice of a business when [older]; the calls land in
    /// [sent].
    SupabaseLinkedInvoiceRepository repository(Object? body, List<Map<String, Object?>> sent, {bool older = false}) =>
        SupabaseLinkedInvoiceRepository(
          SupabaseClient(
            'http://localhost',
            'key',
            httpClient: MockClient((request) async {
              final asked = jsonDecode(request.body) as Map<String, Object?>;
              sent.add(asked);
              final missing = older && asked.containsKey('p_business_id');
              return http.Response(
                jsonEncode(missing ? {'code': PgCode.pgrstFunctionNotFound, 'message': 'no such function'} : body),
                missing ? 404 : 200,
                headers: {'content-type': 'application/json'},
                request: request,
              );
            }),
          ),
        );

    for (final (body, LinkedAnswer said) in [
      ({'state': 'delivered'}, (state: LinkedDeliveryState.delivered, business: '')),
      ({'state': 'not_delivered', 'reason': 'choose'}, (state: LinkedDeliveryState.choose, business: '')),
      ({'state': 'not_delivered', 'reason': 'no_link'}, (state: LinkedDeliveryState.noLink, business: '')),
      (
        {'state': 'not_delivered', 'reason': 'no_link', 'ended_with': 'Bureau Sud'},
        (state: LinkedDeliveryState.ended, business: 'Bureau Sud'),
      ),
      (
        {'state': 'not_delivered', 'reason': 'other_business', 'business': 'Bureau Sud'},
        (state: LinkedDeliveryState.otherBusiness, business: 'Bureau Sud'),
      ),
      ({'state': 'not_delivered', 'reason': 'copy'}, (state: LinkedDeliveryState.copy, business: '')),
      ({'state': 'not_delivered', 'reason': 'of tomorrow'}, (state: LinkedDeliveryState.unanswered, business: '')),
    ]) {
      test('$body is read as ${said.state.name}', () async {
        final sent = <Map<String, Object?>>[];
        expect(await repository(body, sent).deliver('inv-1', 'r', businessId: 'w-a'), said);
        expect(sent, [
          {'p_invoice_id': 'inv-1', 'p_request_id': 'r', 'p_business_id': 'w-a'},
        ]);
      });
    }

    test('an older server gets the invoice of a customer with one link, and never chooses among several', () async {
      final sent = <Map<String, Object?>>[];
      final older = repository({'state': 'delivered'}, sent, older: true);
      expect((await older.deliver('inv-1', 'r', businessId: 'w-a')).state, LinkedDeliveryState.delivered);
      expect(sent.last, {'p_invoice_id': 'inv-1', 'p_request_id': 'r'});
      sent.clear();
      expect((await older.deliver('inv-1', 'r', businessId: 'w-a', ofSeveral: true)).state, LinkedDeliveryState.unanswered);
      expect(sent.single, contains('p_business_id'));
    });

    test('the deliveries name the business, and an older server the day alone', () async {
      final now = await repository([
        {'invoice_id': 'inv-1', 'delivered_at': '2026-12-20T12:00:00Z', 'business_id': 'w-a', 'business': 'Bureau Sud'},
      ], []).deliveriesOf('ws-1');
      expect((now!['inv-1']!.businessId, now['inv-1']!.business), ('w-a', 'Bureau Sud'));
      final before = await repository([
        {'invoice_id': 'inv-1', 'delivered_at': '2026-12-20T12:00:00Z'},
      ], []).deliveriesOf('ws-1');
      expect((before!['inv-1']!.at, before['inv-1']!.business), (DateTime.utc(2026, 12, 20, 12), ''));
    });
  });
}
