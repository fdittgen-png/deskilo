// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Writing to a linked business: the door on an invoice and on a record, the document's number as the first words, the
// conversation that opens, every refusal in words with the text kept, and no door where there is nobody to write to.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/fake_billing_party_links.dart';
import 'package:deskilo/core/demo/data/fake_party_links.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/domain/party_link.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page_parts.dart';
import 'package:deskilo/features/money/presentation/widgets/linked_business_write.dart';
import 'package:deskilo/features/money/presentation/widgets/party_link_card.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _day = DateTime.utc(2026, 12, 22);

const _card = BusinessCard(
  legalName: 'Agence Numa', street: '', postalCode: '', city: '', countryCode: '', vatId: '', legalId: '',
  currency: 'EUR', chargesVat: true,
);

/// The messages a test sends; the next one is refused with [refusal].
class _Links extends Fake implements BusinessLinkRepository {
  Exception? refusal;
  final List<String> sent = [];

  @override
  Future<BusinessCard> card(String linkId) async => _card;

  @override
  Future<String> write(String linkId, String body) async {
    sent.add('$linkId|$body');
    if (refusal case final no?) throw no;
    return 'talk-1';
  }
}

/// The links of the customers of this business: one with the customer of the invoice, in [state].
class _Customers extends FakeBillingPartyLinkRepository {
  _Customers(this.state) : super(businesses: const {});

  final BillingPartyLinkState? state;

  @override
  Future<List<BillingPartyLink>> linksOf(String workspaceId) async => [
    if (state case final state?)
      BillingPartyLink(
        id: 'link-1', subjectId: 'numa', targetWorkspaceId: 'ws-numa', business: 'Agence Numa', state: state,
        requestedAt: _day, decidedAt: _day,
      ),
  ];
}

/// The one link of a supplier.
class _Suppliers extends FakePartyLinkRepository {
  _Suppliers() : super(businesses: const {}, useCode: (_, _) => throw UnimplementedError());

  @override
  Future<List<PartyLink>> linksOf(String workspaceId, PartyLinkKind kind) async => [
    PartyLink(
      id: 'link-2', kind: kind, subjectId: 's-1', targetWorkspaceId: 'ws-numa', business: 'Agence Numa',
      state: BillingPartyLinkState.confirmed,
      requestedAt: _day, decidedAt: _day,
    ),
  ];
}

/// An issued invoice of the linked customer.
final _invoice = Invoice(
  id: '012', workspaceId: 'ws-1', memberId: 'numa', number: '2026-012', issuedAt: DateTime(2026, 9), period: '2026-09',
  title: '2026-09', lines: const [InvoiceLine(label: 'Desk', amountCents: 10000)], totalCents: 10000, currency: 'EUR',
  memberName: 'Agence Numa', memberAddress: '', workspaceName: 'Space', workspaceAddress: '', issuerName: 'Owner',
  signature: 'sig',
);

final _receivable = Receivable(
  invoiceId: '012', customerId: 'numa', customerName: 'Agence Numa', number: '2026-012', currency: 'EUR',
  totalMinor: 10000, openMinor: 10000, issuedOn: DateTime(2026, 9), stage: ReceivableStage.open,
  dueOn: DateTime(2026, 9, 21),
);

/// Draws [page] in an app that also has the messenger's address, which names the conversation it was asked for.
Future<void> _pump(WidgetTester tester, Widget page, _Links links, {
  BillingPartyLinkState? state = BillingPartyLinkState.confirmed,
  List<Override> more = const [],
  Size size = const Size(390, 1200),
  double? textScale,
}) async {
  await pumpApp(
    tester,
    null,
    router: GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => Scaffold(body: SingleChildScrollView(child: page))),
      GoRoute(
        path: '/me/messages',
        builder: (_, state) => Scaffold(body: Text('talk ${state.uri.queryParameters['conversation']}')),
      ),
    ]),
    size: size,
    textScale: textScale,
    overrides: [
      ...standardTestOverrides(partyLinks: _Suppliers()),
      businessLinkRepositoryProvider.overrideWithValue(links),
      billingPartyLinkRepositoryProvider.overrideWithValue(_Customers(state)),
      invoiceMatchesProvider.overrideWith((ref) async => const {}),
      invoiceTransmissionsProvider.overrideWith((ref) async => const {}),
      invoiceRemindersProvider.overrideWith((ref) async => const {}),
      ...more,
    ],
  );
  await tester.pumpAndSettle();
}

/// The menu of the issued invoice.
Widget get _invoiceMenu => InvoiceMoreMenu(invoice: _invoice, receivable: _receivable);

/// The card on the record of the linked supplier.
const _supplierCard = PartyLinkCard(
  workspaceId: 'ws-1', kind: PartyLinkKind.supplier, subjectId: 's-1', subjectName: 'Numa',
  supplier: Supplier(id: 's-1', number: '1', name: 'Agence Numa'),
);

final _more = find.byKey(const ValueKey('invoice-page-more'));
final _menuDoor = find.byKey(const ValueKey('linked-write-entry'));
final _cardDoor = find.byKey(const ValueKey('linked-write-door'));
final _field = find.byKey(const ValueKey('linked-write-field'));
final _send = find.byKey(const ValueKey('linked-write-send'));

/// What stands in the field.
String _written(WidgetTester tester) =>
    tester.widget<EditableText>(find.descendant(of: _field, matching: find.byType(EditableText))).controller.text;

/// Presses what [target] finds and waits until the page rests.
Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _openFromInvoice(WidgetTester tester) async {
  await _tap(tester, _more);
  await _tap(tester, _menuDoor);
}

void main() {
  testWidgets('from an invoice: its number stands first, the message goes over the link and the conversation opens', (tester) async {
    final links = _Links();
    await _pump(tester, _invoiceMenu, links);
    await _openFromInvoice(tester);
    expect(find.byType(LinkedWriteTask), findsOneWidget);
    expect(find.text('Write to Agence Numa'), findsOneWidget);
    expect(_written(tester), 'Invoice 2026-012: ');
    final controller = tester.widget<EditableText>(find.descendant(of: _field, matching: find.byType(EditableText))).controller;
    expect(controller.selection.baseOffset, controller.text.length);
    await tester.enterText(_field, 'Invoice 2026-012: when will you pay?');
    await _tap(tester, _send);
    expect(links.sent, ['link-1|Invoice 2026-012: when will you pay?']);
    expect(find.text('talk |account|talk-1'), findsOneWidget);
  });

  testWidgets('from a record, at 390 px with large text: the field is empty, and nothing is sent without a word', (tester) async {
    final links = _Links();
    await _pump(tester, _supplierCard, links, textScale: 2);
    await tester.ensureVisible(_cardDoor);
    expect(tester.getSize(_cardDoor).height, greaterThanOrEqualTo(48));
    await _tap(tester, _cardDoor);
    expect(_written(tester), isEmpty);
    await _tap(tester, _send);
    expect(links.sent, isEmpty);
    expect(find.text('Please write a message first.'), findsOneWidget);
    await tester.enterText(_field, 'Good morning');
    await _tap(tester, _send);
    expect(links.sent, ['link-2|Good morning']);
  });

  final refusals = <String, (Exception, String)>{
    'blocked, or nobody may write': (
      const PostgrestException(code: PgCode.raiseException, message: 'recipient unavailable'),
      'This person cannot be written to. Nothing was sent.',
    ),
    'the link ended': (
      const PostgrestException(code: DkCode.dku04, message: 'unknown link subject'),
      'The link with this business has ended. Nothing was sent.',
    ),
    'the link ended in the Demo': (
      const BillingPartyLinkRefusal(BillingPartyLinkRefusalKind.unknown),
      'The link with this business has ended. Nothing was sent.',
    ),
    'the person left': (
      const PostgrestException(code: DkCode.dku04, message: 'nobody of the linked business to write to'),
      'The person who agreed to the link has left this business. Nothing was sent.',
    ),
  };
  for (final MapEntry(key: name, value: (error, words)) in refusals.entries) {
    testWidgets('$name: the task says so and keeps the text', (tester) async {
      final links = _Links()..refusal = error;
      await _pump(tester, _invoiceMenu, links);
      await _openFromInvoice(tester);
      await tester.enterText(_field, 'Invoice 2026-012: hello');
      await _tap(tester, _send);
      expect(find.text(words), findsOneWidget);
      expect(_written(tester), 'Invoice 2026-012: hello');
      expect(find.textContaining('talk '), findsNothing);
    });
  }

  testWidgets('no answer: it may have arrived, and it is not sent again by itself', (tester) async {
    final links = _Links()..refusal = TimeoutException('gone');
    await _pump(tester, _invoiceMenu, links);
    await _openFromInvoice(tester);
    await tester.enterText(_field, 'Hello');
    await tester.tap(_send);
    await tester.pumpAndSettle(const Duration(seconds: 5));
    expect(find.textContaining('Your message may have arrived'), findsOneWidget);
    expect(links.sent, hasLength(1));
    // the person sends it again after looking
    links.refusal = null;
    await _tap(tester, _send);
    expect(find.text('talk |account|talk-1'), findsOneWidget);
  });

  for (final state in [null, BillingPartyLinkState.requested, BillingPartyLinkState.revoked]) {
    testWidgets('no door on an invoice whose link is ${state?.name ?? 'not there'}', (tester) async {
      await _pump(tester, _invoiceMenu, _Links(), state: state);
      await _tap(tester, _more);
      expect(find.byKey(const ValueKey('invoice-more-payment')), findsOneWidget);
      expect(_menuDoor, findsNothing);
    });
  }

  testWidgets('no door while messages are switched off', (tester) async {
    await _pump(tester, _supplierCard, _Links(), more: [
      enabledFeaturesSyncProvider.overrideWithValue(const {}),
    ]);
    expect(_cardDoor, findsNothing);
  });

  testWidgets('while filming the door stays and names nobody', (tester) async {
    await _pump(tester, _invoiceMenu, _Links(), more: [recordingPrivacyProvider.overrideWithValue(true)]);
    await _openFromInvoice(tester);
    expect(find.text('Write'), findsOneWidget);
    expect(find.textContaining('Agence Numa'), findsNothing);
  });
}
