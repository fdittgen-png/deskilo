// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The new account of a linked business on the page of the purchase its invoice became: whoever approves reads it too, until the
// purchase is decided.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_approval_reads.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_detail_view.dart';
import 'package:deskilo/features/money/providers/money_workspace_seam.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/workspace/presentation/screens/attention_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'purchase_bill_form_kit.dart';
import 'support/linked_invoice_kit.dart';

const _note = 'linked-invoice-new-account', _words = 'New account. Ask Coworkonti before you pay.';

const _firstAccount = 'FR7630006000011234567890189', _secondAccount = 'DE89370400440532013000';

/// What the entry says of an account its seller was never paid on.
const _new = {
  'account': 'first',
  'accounts': [
    {'account': 'FR7630006000011234567890189', 'bank_code': ''},
  ],
};

/// An inbox that counts how often an entry is read, and answers with [failure] instead while it is set.
class _Inbox extends LinkedInbox {
  _Inbox() : super(LinkedPurchases()) {
    deliver(LinkedInvoiceEntry.of(linkedAnswer(_new)));
  }

  PostgrestException? failure;

  /// The entries the server does not answer to this person.
  final withheld = <String>{};
  int read = 0;

  @override
  Future<LinkedInvoiceEntry> fetchEntry(String documentId) async {
    read++;
    if (failure case final thrown?) throw thrown;
    if (withheld.contains(documentId)) throw const PostgrestException(message: 'unknown document', code: DkCode.dkn01);
    return super.fetchEntry(documentId);
  }
}

/// The page of the purchase [id], for a person who may record and decide.
Widget _page(String id, {PurchaseApprovalDetail? approval}) => PurchaseDetailView(
  workspaceId: 'ws-1',
  purchaseId: id,
  canPay: false,
  canCapture: true,
  canDecide: true,
  approval: approval,
);

/// The delivered invoice of [inbox] as a draft, saved before the page opens; answers its id.
Future<String> _taken(_Inbox inbox) async {
  final entry = await inbox.fetchEntry('e-1');
  inbox.read = 0;
  final draft = PurchaseBillDraft.withLines(
    lines: entry.purchaseLines,
    supplierId: 's-1',
    reference: '0098',
    originalDate: DateTime(2026, 12, 20),
  );
  return (await inbox.takeOver('ws-1', 'e-1', draft, 'r')).purchaseId;
}

/// The purchase [_taken] saves, resting on a second delivered invoice too: e-1 has the account state [first], e-2 [second].
Future<String> _takenWithTwo(_Inbox inbox, {required String first, required String second}) async {
  for (final (id, number, state, account) in [('e-1', '0098', first, _firstAccount), ('e-2', '0099', second, _secondAccount)]) {
    inbox.deliver(
      LinkedInvoiceEntry.of(
        linkedAnswer({
          'id': id,
          'invoice_number': number,
          'account': state,
          'accounts': [
            {'account': account, 'bank_code': ''},
          ],
        }),
      ),
    );
  }
  final purchase = await _taken(inbox);
  final revision = (await inbox.purchases.fetchDetail('ws-1', purchase)).revision;
  await inbox.purchases.linkInboxDocument('ws-1', purchase, revision: revision, documentId: 'e-2', requestId: 'second');
  return purchase;
}

/// Opens the page of the purchase [id] over [inbox].
Future<void> _open(
  WidgetTester tester,
  _Inbox inbox,
  String id, {
  double width = 1440,
  Set<WorkspacePermission>? rights,
  Widget Function(String id)? page,
}) async {
  await openLinked(
    tester,
    inbox,
    width: width,
    features: const {WorkspaceFeature.purchases, WorkspaceFeature.moneyTab, WorkspaceFeature.memberNotifications},
    rights: rights ?? WorkspacePermission.values.toSet(),
    purchasePage: page ?? _page,
    overrides: overConfirmedLink(SentMessages()),
  );
  GoRouter.of(tester.element(find.byType(AttentionScreen))).go('/money/purchases/doc/$id');
  await tester.pumpAndSettle();
}

/// Reads the purchases of the page anew, as the page does after a step.
Future<void> _refresh(WidgetTester tester) async {
  ProviderScope.containerOf(tester.element(find.byType(PurchaseDetailView))).invalidate(purchaseDetailProvider);
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 1440.0]) {
    for (final approve in [true, false]) {
      testWidgets('it stands on the draft and while it waits, gone once ${approve ? 'approved' : 'rejected'}, at $width px', (
        tester,
      ) async {
        final inbox = _Inbox();
        final id = await _taken(inbox);
        await _open(tester, inbox, id, width: width);
        expect(find.text(_words), findsOneWidget);
        expect(find.text('FR7630006000011234567890189'), findsOneWidget);

        Future<int> revision() async => (await inbox.purchases.fetchDetail('ws-1', id)).revision;
        await inbox.purchases.submitBill('ws-1', id, await revision(), 'submit');
        await _refresh(tester);
        expect(find.text(_words), findsOneWidget, reason: 'the person who approves reads it');

        await inbox.purchases.decideBill('ws-1', id, await revision(), approve: approve, reason: 'seen', requestId: 'decide');
        await _refresh(tester);
        expect(billField(_note), findsNothing);
        expect(find.byType(PurchaseDetailView), findsOneWidget);
      });
    }

    testWidgets('Write asks from the page of the purchase and the conversation opens at $width px', (tester) async {
      final inbox = _Inbox();
      await _open(tester, inbox, await _taken(inbox), width: width);
      await takeLinkedOver(tester, key: 'linked-invoice-write');
      await tester.enterText(find.descendant(of: billField('linked-write-field'), matching: find.byType(EditableText)), 'Is it yours?');
      await takeLinkedOver(tester, key: 'linked-write-send');
      expect(find.text('Your message was sent.'), findsOneWidget);
      await takeLinkedOver(tester, key: 'linked-invoice-conversation');
      expect(find.text('talk |account|c-1'), findsOneWidget);
    });
  }

  testWidgets('the page of the approvals, which names no source, says it too', (tester) async {
    final inbox = _Inbox();
    final id = await _taken(inbox);
    final asked = await inbox.purchases.fetchDetail('ws-1', id);
    await inbox.purchases.submitBill('ws-1', id, asked.revision, 'submit');
    final scoped = PurchaseApprovalDetail(
      detail: PurchaseDetail(
        summary: (await inbox.purchases.fetchDetail('ws-1', id)).summary,
        revision: asked.revision,
        lines: asked.lines,
        sources: const [],
      ),
      canApprove: true,
      canReject: true,
    );
    await _open(tester, inbox, id, page: (id) => _page(id, approval: scoped));
    expect(find.text(_words), findsOneWidget);
  });

  testWidgets('a purchase that rests on no received invoice says nothing, and nothing is asked', (tester) async {
    final inbox = _Inbox();
    final own = await inbox.purchases.saveDraft(
      'ws-1',
      'own',
      PurchaseBillDraft.withLines(
        lines: (await inbox.fetchEntry('e-1')).purchaseLines,
        supplierId: 's-1',
        reference: 'P-1',
        originalDate: DateTime(2026, 12, 20),
      ),
    );
    inbox.read = 0;
    await _open(tester, inbox, own);
    expect(find.byType(PurchaseDetailView), findsOneWidget);
    expect((billField(_note).evaluate().length, inbox.read), (0, 0));
  });

  testWidgets('of two invoices, a known account of the first does not hide the new one of the second', (tester) async {
    final inbox = _Inbox();
    await _open(tester, inbox, await _takenWithTwo(inbox, first: 'same', second: 'first'));
    expect(billField(_note), findsOneWidget);
    expect((find.text(_firstAccount).evaluate().length, find.text(_secondAccount).evaluate().length), (0, 1));
  });

  testWidgets('two invoices with a new account each have their note, in the order of the purchase', (tester) async {
    final inbox = _Inbox();
    await _open(tester, inbox, await _takenWithTwo(inbox, first: 'first', second: 'changed'));
    expect(billField(_note), findsNWidgets(2));
    expect(tester.getTopLeft(find.text(_firstAccount)).dy, lessThan(tester.getTopLeft(find.text(_secondAccount)).dy));
  });

  testWidgets('an invoice that is not answered to this person leaves the note of the other', (tester) async {
    final inbox = _Inbox();
    final id = await _takenWithTwo(inbox, first: 'first', second: 'first');
    inbox.withheld.add('e-1');
    await _open(tester, inbox, id);
    expect(billField(_note), findsOneWidget);
    expect(find.text(_secondAccount), findsOneWidget);
    expect(billField('purchase-new-account-retry'), findsNothing);
  });

  testWidgets('whoever may not see the finances is told nothing, and nothing is asked for them', (tester) async {
    final inbox = _Inbox();
    await _open(tester, inbox, await _taken(inbox), rights: const {WorkspacePermission.approveExpenses});
    expect((billField(_note).evaluate().length, inbox.read), (0, 0));
  });

  testWidgets('an older server says nothing', (tester) async {
    final inbox = _Inbox();
    final id = await _taken(inbox);
    inbox.failure = const PostgrestException(message: 'no such function', code: PgCode.pgrstFunctionNotFound);
    await _open(tester, inbox, id);
    expect((billField(_note).evaluate().length, inbox.read), (0, 1));
    expect(billField('purchase-new-account-retry'), findsNothing);
  });

  testWidgets('a read that failed is said and can be asked again', (tester) async {
    final inbox = _Inbox();
    final id = await _taken(inbox);
    inbox.failure = const PostgrestException(message: 'cancelled', code: PgCode.queryCanceled);
    await _open(tester, inbox, id);
    expect(billField('purchase-new-account-retry'), findsOneWidget);
    inbox.failure = null;
    await takeLinkedOver(tester, key: 'purchase-new-account-retry');
    expect(find.text(_words), findsOneWidget);
  });
}
