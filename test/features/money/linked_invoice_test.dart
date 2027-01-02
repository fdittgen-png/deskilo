// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An invoice a linked business sent, at the buyer: named by What needs you, opened filled in one tap, taken over with the second.
import 'dart:async';
import 'dart:io';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/money/application/linked_invoice_take_over.dart';
import 'package:deskilo/features/money/data/supabase_einvoice_inbox_repository.dart';
import 'package:deskilo/features/money/data/supabase_purchase_repository.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/widgets/linked_invoice_open.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_dialogs.dart';
import 'package:deskilo/features/money/providers/einvoice_arrival_providers.dart';
import 'package:deskilo/features/money/providers/einvoice_inbox_providers.dart';
import 'package:deskilo/features/money/providers/expense_schedule_providers.dart';
import 'package:deskilo/features/money/providers/money_workspace_seam.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/workspace/presentation/screens/attention_screen.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import 'purchase_bill_form_kit.dart';
import 'support/linked_invoice_kit.dart';

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('two taps from What needs you give the draft with the amounts of the seller at $width px', (tester) async {
      final inbox = linkedInboxWith();
      await openLinked(tester, inbox, width: width);
      expect(find.textContaining('Invoice 0098 from Coworkonti SARL'), findsOneWidget);
      expect(find.textContaining('793.43'), findsOneWidget);
      expect(find.textContaining('due Jan 5'), findsOneWidget);
      await tapLinkedLine(tester);
      expect(find.text('Invoice 0098 from Coworkonti'), findsOneWidget);
      expect(billField('linked-rate-unknown-2'), findsOneWidget, reason: 'this business has no rate of 4.18 %');
      expect(billField('linked-rate-unknown-0'), findsNothing);
      expect(find.text('Take over'), findsOneWidget);
      await takeLinkedOver(tester);
      final bill = inbox.purchases.sent.single as PurchaseBillDraft;
      expect([for (final l in bill.lines) (l.grossCents, l.taxCents, l.taxRatePercent)], [(12210, 2035, 20.0), (50688, 4608, 10.0), (16445, 660, 4.18)]);
      expect(bill.grossCents, 79343);
      expect([for (final l in bill.lines) l.recoverableTaxCents], [2035, 4608, 660], reason: 'the share follows the presets');
      expect((bill.supplierId, bill.reference, bill.originalDate, bill.dueOn, bill.currency), ('s-1', '0098', DateTime(2026, 12, 20), DateTime(2027, 1, 5), null));
      expect(find.text('draft demo-purchase-1'), findsOneWidget, reason: 'the draft is shown');
    });
  }

  testWidgets('an invoice without lines, or whose lines miss its total, is one line of the total', (tester) async {
    for (final lines in [null, [{'text': 'Desks', 'vat_percent': 20, 'net_cents': 100, 'tax_cents': 20}]]) {
      final entry = LinkedInvoiceEntry.of(linkedAnswer({'lines': lines}));
      expect([for (final l in entry.purchaseLines) (l.grossCents, l.taxCents)], [(79343, 7303)]);
    }
    final inbox = linkedInboxWith({'lines': null});
    await openLinked(tester, inbox);
    await tapLinkedLine(tester);
    expect(tester.widget<Text>(billField('linked-tax-without-rate-0')).data, contains('73.03'));
    await takeLinkedOver(tester);
    final line = inbox.purchases.sent.single.lines.single;
    expect((line.grossCents, line.taxCents, line.taxRatePercent), (79343, 7303, null));
  });

  testWidgets('a lost answer and a second press give the same draft', (tester) async {
    final inbox = linkedInboxWith()..losesFirst = true;
    await openLinked(tester, inbox);
    await tapLinkedLine(tester);
    await takeLinkedOver(tester);
    expect(billField('purchase-save'), findsOneWidget, reason: 'the page stays');
    await takeLinkedOver(tester);
    expect(inbox.requests, hasLength(2));
    expect(inbox.requests.toSet(), hasLength(1));
    expect(inbox.purchases.sent, hasLength(1));
    expect(find.textContaining('Somebody has already'), findsNothing);
    expect(find.text('draft demo-purchase-1'), findsOneWidget);
    // the failure of the first press went with its page, and what was done is read at once
    expect(find.textContaining('is now a draft purchase'), findsOneWidget);
  });

  test('the draft found after a lost answer is one\'s own, any other is somebody else\'s', () async {
    for (final lost in [true, false]) {
      final inbox = linkedInboxWith()..losesFirst = lost;
      final entry = await inbox.fetchEntry('e-1');
      final take = LinkedInvoiceTakeOver(inbox: inbox, workspaceId: 'ws-1', entry: entry, shown: entry);
      final draft = oneLineBill(grossCents: 79343, supplierId: 's-1');
      if (lost) {
        await expectLater(take.send(draft), throwsA(isA<TimeoutException>()));
      } else {
        inbox.purchases.inboxEvidence['e-1'] = 'theirs';
      }
      expect((await take.send(draft)).created, lost);
    }
  });

  testWidgets('an order the person picks is linked and adds no line', (tester) async {
    final orders = BillOrders([billOrder('PO-1', [5000])]);
    final inbox = linkedInboxWith();
    await openLinked(
      tester,
      inbox,
      features: const {WorkspaceFeature.purchases, WorkspaceFeature.moneyTab, WorkspaceFeature.purchaseOrders},
      overrides: [purchaseOrderRepositoryProvider.overrideWithValue(orders)],
    );
    await tapLinkedLine(tester);
    await tester.tap(billField('purchase-order-link'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('PO-1').last);
    await tester.pumpAndSettle();
    await takeLinkedOver(tester);
    expect((inbox.purchases.sent.single as PurchaseBillDraft).grossCents, 79343);
    expect(orders.links, hasLength(1));
  });

  testWidgets('taken over by somebody else meanwhile: it is said and that draft is shown', (tester) async {
    final inbox = linkedInboxWith();
    await openLinked(tester, inbox);
    await tapLinkedLine(tester);
    inbox.purchases.inboxEvidence['e-1'] = 'theirs';
    await takeLinkedOver(tester);
    expect(find.textContaining('Somebody has already taken this invoice over'), findsOneWidget);
    expect(find.text('draft theirs'), findsOneWidget);
    expect(inbox.purchases.sent, isEmpty);
  });

  for (final (code, words) in [
    (DkCode.dkn01, 'not here any more'),
    (PgCode.featureNotSupported, 'switched off'),
    (DkCode.dk409, 'used for something else'),
    (DkCode.dkg11, 'another supplier'),
    (DkCode.dkd01, 'already decided'),
    (DkCode.dkx09, 'recorded already'),
    ('XX000', 'was not taken over'),
  ]) {
    testWidgets('the refusal $code is said and the page stays', (tester) async {
      final inbox = linkedInboxWith()..refusal = code;
      await openLinked(tester, inbox);
      await tapLinkedLine(tester);
      await tester.enterText(find.descendant(of: billField('purchase-reference'), matching: find.byType(EditableText)), '0098-b');
      await takeLinkedOver(tester);
      expect(tester.widget<Text>(billField('linked-invoice-refused')).data, contains(words));
      expect(find.text('0098-b'), findsOneWidget);
    });
  }

  testWidgets('a credit note asks for its bill where none is recorded, and names the number', (tester) async {
    await openLinked(tester, linkedInboxWith({'document_type': '381', 'credited_number': '0077'}));
    expect(find.textContaining('Credit note 0098 from Coworkonti SARL'), findsOneWidget);
    await tapLinkedLine(tester);
    expect(tester.widget<Text>(billField('linked-credit-bill-missing')).data, contains('0077'));
  });

  testWidgets('a credit note opens on its bill and is taken over with the lines of the seller', (tester) async {
    final purchases = LinkedPurchases();
    final bill = await purchases.saveDraft('ws-1', 'r', oneLineBill(grossCents: 79343, taxCents: 7303, supplierId: 's-1', reference: '0077'));
    purchases.sent.clear();
    final inbox = LinkedInbox(purchases)
      ..deliver(LinkedInvoiceEntry.of(linkedAnswer({
        'document_type': '381',
        'credited_number': '0077',
        'credited_purchase': {'id': bill, 'reference': '0077', 'state': 'approved'},
      })));
    await openLinked(tester, inbox);
    await tapLinkedLine(tester);
    expect(billField('credit-note-for-bill'), findsOneWidget);
    expect(billField('linked-invoice-lines'), findsOneWidget);
    await takeLinkedOver(tester, key: 'credit-note-save');
    final note = purchases.sent.single as SupplierCreditNoteDraft;
    expect((note.billId, note.reference, note.originalDate, note.grossCents), (bill, '0098', DateTime(2026, 12, 20), 79343));
    expect([for (final l in note.lines) l.taxCents], [2035, 4608, 660]);
  });

  testWidgets('without the right to manage purchases the invoice is read and not taken over', (tester) async {
    await openLinked(tester, linkedInboxWith(), rights: const {WorkspacePermission.approveExpenses, WorkspacePermission.viewFinances});
    await tapLinkedLine(tester);
    expect(billField('linked-invoice-reader'), findsOneWidget);
    expect(find.textContaining('Desks'), findsOneWidget);
    expect(find.text('Take over'), findsNothing);
  });

  testWidgets('the filled bill and the reading of an invoice open from any page', (tester) async {
    final inbox = linkedInboxWith();
    final entry = await inbox.fetchEntry('e-1');
    final take = LinkedInvoiceTakeOver(inbox: inbox, workspaceId: 'ws-1', entry: entry, shown: entry);
    await pumpBill(
      tester,
      Consumer(
        builder: (context, ref, _) => Column(
          children: [
            TextButton(onPressed: () => showDeliveredBillDialog(context, take), child: const Text('bill')),
            TextButton(onPressed: () => LinkedInvoiceFlow(ref).open(context, 'ws-1', 'e-1'), child: const Text('flow')),
          ],
        ),
      ),
      purchases: inbox.purchases,
      overrides: [
        eInvoiceInboxRepositoryProvider.overrideWithValue(inbox),
        mayCapturePurchasesProvider.overrideWithValue(false),
      ],
    );
    await tester.tap(find.text('bill'));
    await tester.pumpAndSettle();
    expect(find.text('Take over'), findsOneWidget);
    await tester.tap(billField('purchase-cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('flow'));
    await tester.pumpAndSettle();
    expect(find.byType(LinkedInvoiceReader), findsOneWidget);
  });

  testWidgets('several are one line with their number, and the page of purchases lists them', (tester) async {
    final inbox = linkedInboxWith()..deliver(LinkedInvoiceEntry.of(linkedAnswer({'id': 'e-2', 'invoice_number': '0099'})));
    await openLinked(tester, inbox);
    await tester.tap(find.text('Take over 2 invoices of linked businesses'));
    await tester.pumpAndSettle();
    expect(billField('linked-invoice-e-1'), findsOneWidget);
    expect(billField('linked-invoice-e-2'), findsOneWidget);
  });

  testWidgets('without the purchases nothing of it is shown', (tester) async {
    await openLinked(tester, linkedInboxWith(), features: const {WorkspaceFeature.moneyTab});
    expect(find.textContaining('0098'), findsNothing);
  });

  test('an entry waits as the server counts it: not in a draft, not in a purchase that waits', () {
    final free = LinkedInvoiceEntry.of(linkedAnswer()).document;
    final held = free.copyWith(purchaseId: 'p');
    expect(linkedInvoiceWaits(free), isTrue);
    for (final state in PurchaseState.values) {
      expect(linkedInvoiceWaits(held, purchaseState: state), state != PurchaseState.draft && state != PurchaseState.pending, reason: state.name);
    }
    expect(linkedInvoiceWaits(free.copyWith(status: InboxStatus.matched)), isFalse);
  });

  testWidgets('What needs you counts what the server counts, an entry that came both ways once', (tester) async {
    final sql = File('supabase/schema/functions/my_waiting_v1.sql').readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');
    expect(sql, contains("i.origin = 'file' and r.files or i.source_invoice_id is not null and r.linked and not exists"));
    final waits = RegExp(r"i\.status = '(\w+)'").firstMatch(sql)!.group(1);
    final held = RegExp(r'd\.state in \(([^)]*)\)').firstMatch(sql)!.group(1)!.replaceAll("'", '').split(', ');
    final documents = <InboxDocument>[];
    var counted = 0;
    for (final (origin, source) in [('file', null), ('linked', 'i'), ('file', 'i')]) {
      for (final status in ['received', 'matched', 'rejected']) {
        for (final state in [null, 'draft', 'pending', 'approved', 'rejected', 'cancelled']) {
          final row = linkedAnswer({'id': 'e-${documents.length}', 'origin': origin, 'source_invoice_id': source, 'status': status});
          documents.add(InboxDocument.fromRow(row).copyWith(purchaseId: state));
          if (status == waits && (origin == 'file' || !held.contains(state))) counted++;
        }
      }
    }
    await openLinked(
      tester,
      linkedInboxWith(),
      features: WorkspaceFeature.values.toSet(),
      overrides: [
        eInvoiceInboxProvider.overrideWith((ref, ws) async => documents),
        eInvoiceDeliveriesProvider.overrideWith((ref, ws) async => const []),
        purchasesProvider.overrideWith(
          (ref, ws) async => [
            for (final state in ['draft', 'pending', 'approved', 'rejected', 'cancelled'])
              PurchaseSummary.fromRow({'id': state, 'kind': 'bill', 'state': state, 'currency': 'EUR'}),
          ],
        ),
      ],
    );
    final lines = await ProviderScope.containerOf(tester.element(find.byType(AttentionScreen))).read(attentionProvider.future);
    final said = [for (final l in lines) if (const {'linkedInvoices', 'eInvoiceInbox'}.contains(l.subject)) l.count];
    expect((counted, said.fold(0, (a, b) => a + b)), (16, 16));
  });

  test('a row of an older server is a file and nothing is to be checked', () {
    final row = {...linkedAnswer()}..remove('origin')..remove('check_reasons');
    final d = InboxDocument.fromRow(row);
    expect((d.isDelivered, d.isFile), (false, true));
    expect(d.checkReasons, isEmpty);
  });

  // a server without the linked channel, and one that has it and does not say yet what two invoices with one number differ in
  for (final (lacks, asks) in [('origin', 3), ('same_number_as', 2)]) {
    test('a server without $lacks is asked again without the columns it lacks', () async {
      final asked = <String>[];
      final client = SupabaseClient('https://old.example', 'key', httpClient: MockClient((request) async {
        final columns = request.url.queryParameters['select'] ?? '';
        asked.add(columns);
        const json = {'content-type': 'application/json'};
        return columns.contains(lacks)
            ? http.Response('{"code":"${PgCode.undefinedColumn}","message":"column einvoice_inbox.$lacks does not exist"}', 400, headers: json, request: request)
            : http.Response('[]', 200, headers: json, request: request);
      }));
      addTearDown(client.dispose);
      expect(await SupabaseEInvoiceInboxRepository(client, SupabasePurchaseRepository(client)).fetchInbox('ws-1'), isEmpty);
      expect(asked, hasLength(asks));
      expect(asked.last, isNot(contains(lacks)));
    });
  }

  testWidgets('the order the invoice names is chosen, and the lines stay those of the invoice', (tester) async {
    final orders = BillOrders([billOrder('PO-1', [5000])]);
    final inbox = linkedInboxWith({'order_reference': 'PO-1', 'order': {'id': 'PO-1', 'number': 'PO-1', 'state': 'sent'}});
    await openLinked(
      tester,
      inbox,
      features: const {WorkspaceFeature.purchases, WorkspaceFeature.moneyTab, WorkspaceFeature.purchaseOrders},
      overrides: [purchaseOrderRepositoryProvider.overrideWithValue(orders)],
    );
    await tapLinkedLine(tester);
    expect(find.descendant(of: billField('purchase-order-link'), matching: find.textContaining('PO-1')), findsWidgets);
    await takeLinkedOver(tester);
    expect((inbox.purchases.sent.single as PurchaseBillDraft).grossCents, 79343);
    expect(orders.links, [(inbox.purchases.inboxEvidence['e-1'], 'PO-1')]);
  });
}
