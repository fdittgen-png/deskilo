// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A buyer that got an invoice of a linked business: the entry as the server answers it, its inbox and purchases, and the pages.
import 'dart:async';

import 'package:deskilo/core/demo/data/einvoice_inbox_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/domain/business_link.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/domain/party_link.dart';
import 'package:deskilo/features/money/presentation/screens/money_hubs_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/features/money/providers/einvoice_inbox_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/money_workspace_seam.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/presentation/screens/attention_screen.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../helpers/mock_providers.dart';
import '../../../helpers/test_workspace_context.dart';
import '../purchase_bill_form_kit.dart';

/// The entry as the server answers it: the invoice of 793.43 with two rates, [over] being changed in it.
Map<String, Object?> linkedAnswer([Map<String, Object?> over = const {}]) => {
  'id': 'e-1', 'origin': 'linked', 'has_file': false, 'status': 'received', 'reject_reason': null,
  'document_type': '380', 'invoice_number': '0098', 'issue_date': '2026-12-20', 'due_date': '2027-01-05',
  'currency': 'EUR', 'supplier_name': 'Coworkonti SARL', 'supplier_vat_id': '', 'net_cents': 72040, 'tax_cents': 7303, 'gross_cents': 79343,
  'lines': [
    {'kind': '', 'text': 'Desks', 'quantity': 1, 'unit': '', 'vat_percent': 20, 'net_cents': 10175, 'tax_cents': 2035, 'supply': 'service'},
    {'kind': '', 'text': 'Meals', 'quantity': 2, 'unit': 'day', 'vat_percent': 10, 'net_cents': 46080, 'tax_cents': 4608, 'supply': 'service'},
    {'kind': '', 'text': 'Paper', 'quantity': 1, 'unit': '', 'vat_percent': 4.18, 'net_cents': 15785, 'tax_cents': 660, 'supply': 'goods'},
  ],
  'check_reasons': <String>[], 'supplier': {'id': 's-1', 'number': '401', 'name': 'Coworkonti', 'status': 'active'},
  'account': 'none', 'accounts': null, 'order_reference': null, 'order': null, 'credited_number': null, 'credited_purchase': null, 'purchase': null,
  ...over,
};

/// An inbox that notes each request, loses the answer to the first one where [losesFirst], and refuses all with [refusal].
class LinkedInbox extends FakeEInvoiceInboxRepository {
  LinkedInbox(this.purchases) {
    evidenceOf = (id) => purchases.inboxEvidence[id];
    recordPurchase = (ws, id, draft, request) async {
      final saved = await purchases.saveDraft(ws, request, draft);
      final revision = (await purchases.fetchDetail(ws, saved)).revision;
      await purchases.linkInboxDocument(ws, saved, revision: revision, documentId: id, requestId: '$request:link');
      return saved;
    };
  }

  final LinkedPurchases purchases;
  bool losesFirst = false;
  String? refusal;
  final requests = <String>[];

  @override
  Future<TakenOver> takeOver(String workspaceId, String documentId, PurchaseDraft draft, String requestId) async {
    requests.add(requestId);
    if (refusal case final code?) throw PostgrestException(message: 'refused', code: code);
    final said = await super.takeOver(workspaceId, documentId, draft, requestId);
    if (losesFirst && requests.length == 1) throw TimeoutException('no answer');
    return said;
  }
}

/// The purchases, which keep what they are sent.
class LinkedPurchases extends FakePurchaseRepository {
  final sent = <PurchaseDraft>[];

  @override
  Future<String> saveDraft(String workspaceId, String requestId, PurchaseDraft draft) {
    sent.add(draft);
    return super.saveDraft(workspaceId, requestId, draft);
  }
}

/// Shows What needs you and the page of purchases over [inbox] in a window [width] wide; [purchasePage] is the page of one
/// purchase, else its id is written there.
Future<void> openLinked(
  WidgetTester tester,
  LinkedInbox inbox, {
  double width = 1440,
  Set<WorkspaceFeature> features = const {WorkspaceFeature.purchases, WorkspaceFeature.moneyTab},
  Set<WorkspacePermission> rights = const {
    WorkspacePermission.approveExpenses,
    WorkspacePermission.viewFinances,
    WorkspacePermission.managePurchases,
  },
  List<Override> overrides = const [],
  Widget Function(String id)? purchasePage,
}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/attention',
    routes: [
      GoRoute(path: '/attention', builder: (_, _) => const AttentionScreen()),
      GoRoute(path: '/me/messages', builder: (_, state) => Scaffold(body: Text('talk ${state.uri.queryParameters['conversation']}'))),
      GoRoute(
        path: '/money/purchases',
        builder: (_, state) => PurchasesHubScreen(opensInvoice: state.uri.queryParameters['invoice']),
        routes: [
          GoRoute(
            path: 'doc/:id',
            builder: (_, state) {
              final id = state.pathParameters['id']!;
              return Scaffold(body: purchasePage?.call(id) ?? Text('draft $id'));
            },
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
        testReadyWorkspaceContext(),
        enabledFeaturesSyncProvider.overrideWithValue(features),
        myPermissionsProvider.overrideWithValue(rights),
        eInvoiceInboxRepositoryProvider.overrideWithValue(inbox),
        purchaseRepositoryProvider.overrideWithValue(inbox.purchases),
        suppliersProvider.overrideWith((ref, ws) async => const [Supplier(id: 's-1', number: '401', name: 'Coworkonti')]),
        supplierCountryProvider.overrideWith((ref, key) async => ''),
        vatRatesProvider.overrideWith((ref) async => billRates),
        businessChargesVatProvider.overrideWithValue(true),
        spaceCurrencyProvider.overrideWithValue('EUR'),
        ...overrides,
      ],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// An inbox holding the entry [over] changes, over purchases of its own.
LinkedInbox linkedInboxWith([Map<String, Object?> over = const {}]) => LinkedInbox(LinkedPurchases())..deliver(LinkedInvoiceEntry.of(linkedAnswer(over)));

/// Taps the one line of What needs you about a delivered invoice.
Future<void> tapLinkedLine(WidgetTester tester) async {
  await tester.tap(find.textContaining('0098').first);
  await tester.pumpAndSettle();
}

/// Presses "Take over".
Future<void> takeLinkedOver(WidgetTester tester, {String key = 'purchase-save'}) async {
  await tester.ensureVisible(billField(key));
  await tester.tap(billField(key));
  await tester.pumpAndSettle();
}

/// Sends messages over a link, and keeps them.
class SentMessages implements BusinessLinkRepository {
  final written = <(String, String)>[];

  @override
  Future<String> write(String linkId, String body) async {
    written.add((linkId, body));
    return 'c-1';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The messages go over this confirmed link of the supplier, kept by [links].
List<Override> overConfirmedLink(SentMessages links) => [
  businessLinkRepositoryProvider.overrideWithValue(links),
  partyLinksProvider.overrideWith(
    (ref, key) async => [
      PartyLink(
        id: 'l-1',
        kind: PartyLinkKind.supplier,
        subjectId: 's-1',
        targetWorkspaceId: 'ws-9',
        state: BillingPartyLinkState.confirmed,
        requestedAt: DateTime(2026),
        business: 'Coworkonti',
      ),
    ],
  ),
];
