// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is said beside an invoice of a linked business, and the way back from its draft to the page of purchases.
import 'package:deskilo/core/links/link_launcher.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/supplier_contact.dart';
import 'package:deskilo/features/money/presentation/widgets/einvoice_inbox_section.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/einvoice_inbox_providers.dart';
import 'package:deskilo/features/money/providers/expense_schedule_providers.dart';
import 'package:deskilo/features/money/providers/money_workspace_seam.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'purchase_bill_form_kit.dart';
import 'support/linked_invoice_kit.dart';

/// Goes back as the platform's Back does, then makes the window as wide as [other], which builds the page anew.
Future<void> _backAndResize(WidgetTester tester, double other) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  _expectOnPurchases();
  tester.view.physicalSize = Size(other, 1600);
  await tester.pumpAndSettle();
  _expectOnPurchases();
}

/// Presses the control [key].
Future<void> _press(WidgetTester tester, String key) => takeLinkedOver(tester, key: key);

/// Writes [text] into the field [key].
Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(find.descendant(of: billField(key), matching: find.byType(EditableText)), text);
  await tester.pump();
}

/// The page of purchases is shown and nothing is open over it.
void _expectOnPurchases() {
  expect(find.textContaining(RegExp('^draft ')), findsNothing);
  expect(billField('purchase-save'), findsNothing);
  expect(find.byType(AlertDialog), findsNothing);
  expect(billField('purchases-hub-own-expense').evaluate().isNotEmpty || find.text('Purchases').evaluate().isNotEmpty, isTrue);
}

/// What the entry says where the account is [state], with the one it names.
Map<String, Object?> _account(String state) => {
  'account': state,
  'accounts': [
    {'account': 'FR7630006000011234567890189', 'bank_code': 'AGRIFRPP'},
  ],
};

/// The supplier's contacts: one with [email].
Override _contact(String email) => supplierContactsProvider.overrideWith(
  (ref, key) async => [SupplierContact(id: 'c', supplierId: 's-1', name: 'Zoe', roleId: 'r', email: email)],
);

/// The three reasons of the server with a word of their sentences.
const _reasons = [('same_number', 'with this number is already here'), ('tax_number', 'tax number'), ('pay_to', 'came twice'), ('newer', 'closely')];

void main() {
  for (final width in [390.0, 1440.0]) {
    for (final state in ['first', 'changed', 'same', 'none']) {
      testWidgets('an account that is $state at $width px', (tester) async {
        final asks = state == 'first' || state == 'changed';
        await openLinked(tester, linkedInboxWith(_account(state)), width: width, overrides: [_contact('')]);
        await tapLinkedLine(tester);
        expect(find.text('New account. Ask Coworkonti before you pay.'), asks ? findsOneWidget : findsNothing);
        expect(find.textContaining('FR7630006000011234567890189 · AGRIFRPP'), asks ? findsOneWidget : findsNothing);
        expect(billField('linked-invoice-write'), findsNothing, reason: 'there is no way to write');
        expect(find.textContaining(RegExp('save.*account', caseSensitive: false)), findsNothing);
        await takeLinkedOver(tester);
        expect(find.textContaining(RegExp('^draft ')), findsOneWidget, reason: 'a note blocks nothing');
      });
    }

    testWidgets('Write sends the message and keeps the invoice with what was typed at $width px', (tester) async {
      final links = SentMessages();
      await openLinked(
        tester,
        linkedInboxWith(_account('changed')),
        width: width,
        features: const {WorkspaceFeature.purchases, WorkspaceFeature.moneyTab, WorkspaceFeature.memberNotifications},
        rights: WorkspacePermission.values.toSet(),
        overrides: [...overConfirmedLink(links), _contact('zoe@coworkonti.example')],
      );
      await tapLinkedLine(tester);
      await _type(tester, 'purchase-reference', '0098-b');
      await _press(tester, 'linked-invoice-write');
      await _type(tester, 'linked-write-field', 'Is it yours?');
      await _press(tester, 'linked-write-send');
      expect(links.written, [('l-1', 'Is it yours?')]);
      expect(find.text('0098-b'), findsOneWidget);
      expect(find.text('Your message was sent.'), findsOneWidget);
      expect(billField('linked-invoice-write'), findsNothing, reason: 'it was asked; the conversation is where it goes on');

      // the way to the conversation leaves the form, so it asks first; keeping leaves everything as it is
      await _press(tester, 'linked-invoice-conversation');
      await _press(tester, 'unsaved-changes-keep');
      expect(find.text('0098-b'), findsOneWidget);
      await _press(tester, 'linked-invoice-conversation');
      await _press(tester, 'unsaved-changes-discard');
      expect(find.text('talk |account|c-1'), findsOneWidget);
      expect(billField('purchase-save'), findsNothing, reason: 'the invoice does not stay over the conversation');
    });

    testWidgets('from an invoice nobody changed, the conversation opens without a question at $width px', (tester) async {
      await openLinked(
        tester,
        linkedInboxWith(_account('first')),
        width: width,
        features: const {WorkspaceFeature.purchases, WorkspaceFeature.moneyTab, WorkspaceFeature.memberNotifications},
        rights: WorkspacePermission.values.toSet(),
        overrides: overConfirmedLink(SentMessages()),
      );
      await tapLinkedLine(tester);
      await _press(tester, 'linked-invoice-write');
      await _type(tester, 'linked-write-field', 'Is it yours?');
      await _press(tester, 'linked-write-send');
      await _press(tester, 'linked-invoice-conversation');
      expect(find.text('talk |account|c-1'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('without a link to write over, Write opens a mail to the supplier at $width px', (tester) async {
      final opened = <Uri>[];
      await openLinked(
        tester,
        linkedInboxWith(_account('first')),
        width: width,
        overrides: [
          _contact('zoe@coworkonti.example'),
          linkLauncherProvider.overrideWithValue((uri) async {
            opened.add(uri);
            return true;
          }),
        ],
      );
      await tapLinkedLine(tester);
      await _press(tester, 'linked-invoice-write');
      expect((opened.single.scheme, opened.single.path), ('mailto', 'zoe@coworkonti.example'));
      expect(opened.single.queryParameters['subject'], 'Invoice 0098 from Coworkonti');
    });

    for (final (reason, words) in _reasons) {
      testWidgets('$reason is said in the list and on the invoice, which can be taken over, at $width px', (tester) async {
        await openLinked(tester, linkedInboxWith({'check_reasons': [reason]}), width: width);
        await tapLinkedLine(tester);
        expect(find.textContaining(words), findsWidgets);
        await _press(tester, 'purchase-cancel');
        final entry = billField('linked-invoice-e-1');
        expect(find.descendant(of: entry, matching: find.text('To check')), findsOneWidget);
        expect(find.descendant(of: entry, matching: find.textContaining(words)), findsOneWidget);
        await _press(tester, 'linked-invoice-e-1');
        await takeLinkedOver(tester);
        expect(find.textContaining(RegExp('^draft ')), findsOneWidget);
      });
    }

    testWidgets('while filming the seller, the number and the account are invented, and the true number is saved, at $width px', (tester) async {
      final inbox = linkedInboxWith({..._account('first'), 'check_reasons': ['tax_number']});
      await openLinked(
        tester,
        inbox,
        width: width,
        overrides: [
          recordingPrivacyProvider.overrideWithValue(true),
          recordedSupplierKeysProvider.overrideWith((ref, ws) async => const {'s-1': 'k'}),
          recordedSupplierPartiesProvider.overrideWith((ref, ws) async => const {}),
          _contact('zoe@coworkonti.example'),
        ],
      );
      await tester.tap(find.textContaining('Invoice REF').first);
      await tester.pumpAndSettle();
      expect(billField('linked-invoice-new-account'), findsOneWidget);
      expect(find.descendant(of: billField('purchase-reference'), matching: find.textContaining('REF ')), findsOneWidget);
      for (final real in ['0098', 'Coworkonti', 'FR7630', 'AGRIFRPP']) {
        expect(find.textContaining(real), findsNothing, reason: real);
      }
      expect(billField('linked-invoice-write'), findsNothing, reason: 'the mail program would show the address');
      await takeLinkedOver(tester);
      expect((inbox.purchases.sent.single as PurchaseBillDraft).reference, '0098');
    });

    testWidgets('the inbox says where each invoice came from, and what is to be checked, at $width px', (tester) async {
      tester.view.physicalSize = Size(width, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Map<String, Object?> row(String id, Map<String, Object?> over) => linkedAnswer({'id': id, 'invoice_number': 'N-$id', ...over});
      final old = row('old', {})..remove('origin');
      final documents = [
        for (final r in [
          row('sent', {'check_reasons': ['same_number', 'pay_to']}),
          row('file', {'origin': 'file', 'source_invoice_id': null, 'syntax': 'ubl'}),
          row('both', {'origin': 'file', 'source_invoice_id': 'i', 'syntax': 'ubl'}),
          row('later', {'origin': 'linked', 'source_invoice_id': 'i', 'syntax': 'cii'}),
          old,
        ])
          InboxDocument.fromRow(r),
      ];
      final inbox = linkedInboxWith();
      await pumpBill(
        tester,
        const SingleChildScrollView(child: EInvoiceInboxSection(workspaceId: 'ws-1')),
        purchases: inbox.purchases,
        overrides: [
          eInvoiceInboxRepositoryProvider.overrideWithValue(inbox),
          eInvoiceInboxProvider.overrideWith((ref, ws) async => documents),
          mayCapturePurchasesProvider.overrideWithValue(false),
        ],
      );
      await tester.pumpAndSettle();
      Finder said(String id, Pattern words) => find.descendant(of: billField('inbox-$id'), matching: find.textContaining(words));
      expect(said('sent', 'From the linked business'), findsOneWidget);
      expect(said('sent', 'as a file'), findsNothing);
      expect(said('file', 'As a file'), findsOneWidget);
      expect(said('both', 'From the linked business and as a file'), findsOneWidget);
      expect(said('later', 'From the linked business and as a file'), findsOneWidget);
      expect(said('old', RegExp('file|linked business')), findsNothing);
      expect(said('sent', 'with this number is already here'), findsOneWidget);
      expect(said('sent', 'came twice'), findsOneWidget);
      expect(said('file', 'To check'), findsNothing);
    });
  }

  testWidgets('a credit note names no account to ask about', (tester) async {
    await openLinked(tester, linkedInboxWith({..._account('first'), 'document_type': '381', 'credited_number': '0077'}));
    await tapLinkedLine(tester);
    expect(billField('linked-credit-bill-missing'), findsOneWidget);
    expect(billField('linked-invoice-new-account'), findsNothing);
  });

  for (final (width, other) in [(390.0, 1440.0), (1440.0, 390.0)]) {
    testWidgets('Back from the draft lands on the purchases, and nothing opens again, at $width px', (tester) async {
      final inbox = linkedInboxWith();
      await openLinked(tester, inbox, width: width);
      await tapLinkedLine(tester);
      await takeLinkedOver(tester);
      expect(find.textContaining(RegExp('^draft ')), findsOneWidget);
      await _backAndResize(tester, other);
    });

    testWidgets('Back from a draft that was there before lands on the purchases at $width px', (tester) async {
      final inbox = linkedInboxWith({'purchase': {'id': 'theirs', 'state': 'draft'}});
      await openLinked(tester, inbox, width: width);
      await tapLinkedLine(tester);
      expect(find.text('draft theirs'), findsOneWidget);
      await _backAndResize(tester, other);
    });

    testWidgets('an invoice that was closed stays closed at $width px', (tester) async {
      await openLinked(tester, linkedInboxWith(), width: width);
      await tapLinkedLine(tester);
      await _press(tester, 'purchase-cancel');
      await _resizeOnly(tester, other);
    });
  }
}

/// Makes the window as wide as [other] and expects the page of purchases alone.
Future<void> _resizeOnly(WidgetTester tester, double other) async {
  tester.view.physicalSize = Size(other, 1600);
  await tester.pumpAndSettle();
  _expectOnPurchases();
}
