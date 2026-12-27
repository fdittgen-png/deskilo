// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where an invoice cannot be e-mailed for want of an address: the page says what is typed and why it is none, and leads
// whoever may change it to the record where it is entered. Back from there the invoice can be sent.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/navigation/feature_sheets.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/invoice_mail.dart';
import 'package:deskilo/features/money/domain/reminder_mail.dart';
import 'package:deskilo/features/money/presentation/invoice_email_actions.dart';
import 'package:deskilo/features/money/presentation/mail_refusal_text.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/invoice_mail_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/own_records.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _id = 'c-1';

/// The invoice of the customer [_id].
final _invoice = Invoice(
  id: 'inv-1',
  workspaceId: demoFirstSpaceId,
  memberId: _id,
  number: 'F-2026-0009',
  issuedAt: DateTime.utc(2026, 3),
  title: 'March',
  lines: const [InvoiceLine(label: 'Desk', amountCents: 12000)],
  totalCents: 12000,
  currency: 'EUR',
  memberName: 'Hanna Weiss',
  memberAddress: '',
  workspaceName: 'W',
  workspaceAddress: '',
  issuerName: 'O',
  signature: '',
);

/// The server's answer for a customer billed from [_Mail.customers]: the address of the record, or what is typed there.
class _Mail implements InvoiceMail {
  _Mail(this.customers, this.sends);

  final FakeBillingCustomerRepository customers;
  final List<InvoiceMailSend> sends;

  @override
  Future<InvoiceMailView> state(String workspaceId, String invoiceId) async {
    final typed = customers.of(workspaceId).where((p) => p.subjectId == _id).firstOrNull?.draft.email ?? '';
    final fits = typed.contains('@') && typed.contains('.');
    return InvoiceMailView.fromJson({
      'available': fits,
      'recipient': fits ? typed : '',
      'reason': fits ? '' : 'no_address',
      'address_problem': fits ? '' : typed,
    }).withSends(sends);
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The answer with the e-mails sent before.
extension on InvoiceMailView {
  InvoiceMailView withSends(List<InvoiceMailSend> sends) => InvoiceMailView(
    available: available,
    recipient: recipient,
    reason: reason,
    addressProblem: addressProblem,
    sends: sends,
  );
}

/// The member [id], with an account or run by the business.
Member _member({required bool managed, String id = _id}) => Member(
  id: id,
  workspaceId: demoFirstSpaceId,
  userId: managed ? '' : 'user-9',
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.active,
  subscriptionPct: 0,
  joinedAt: DateTime.utc(2026),
);

Finder _key(String key) => find.byKey(ValueKey(key));

/// The e-mail part of the invoice page of a customer billed at [email] (null: no billing record), who is also [member],
/// for a person with every right but [without]. With [stays] the record [_id] was joined into that one, a customer's with
/// [staysEmail], else a member's that the business manages. Returns whose member page was asked for.
Future<List<String>> _open(
  WidgetTester tester, {
  String? email,
  Member? member,
  WorkspacePermission? without,
  bool filming = false,
  List<InvoiceMailSend> sends = const [],
  String? stays,
  String? staysEmail,
}) async {
  final opened = <String>[];
  final customers = FakeBillingCustomerRepository();
  if (email != null) {
    customers.seed(
      demoFirstSpaceId,
      BillingParty(
        subjectId: _id,
        revision: 1,
        draft: BillingPartyDraft(firstName: 'Hanna', lastName: 'Weiss', city: 'Leipzig', email: email),
      ),
    );
  }
  if (stays != null && staysEmail != null) {
    customers.seed(
      demoFirstSpaceId,
      BillingParty(
        subjectId: stays,
        revision: 1,
        draft: BillingPartyDraft(firstName: 'Johanna', lastName: 'Weiss', city: 'Dresden', email: staysEmail),
      ),
    );
  }
  final invoiced = stays == null ? member : member?.copyWith(joinedInto: stays);
  final kept = stays == null ? null : _member(managed: true, id: stays);
  await pumpApp(
    tester,
    ProviderScope(
      overrides: [
        memberProfileOpenerProvider.overrideWithValue((context, ref, {required memberId}) async => opened.add(memberId)),
      ],
      child: Scaffold(body: SingleChildScrollView(child: InvoiceEmailPanel(invoice: _invoice))),
    ),
    overrides: [
      ...standardTestOverrides(),
      myPermissionsProvider.overrideWithValue({
        for (final p in WorkspacePermission.values)
          if (p != without) p,
      }),
      enabledFeaturesSyncProvider.overrideWithValue({
        for (final f in WorkspaceFeature.values)
          if (filming || f != WorkspaceFeature.recordingPrivacy) f,
      }),
      workspaceMembersProvider.overrideWith((ref) async => ownRecordsOf([?invoiced, ?kept])),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      invoiceMailProvider.overrideWithValue(_Mail(customers, sends)),
    ],
  );
  await tester.pumpAndSettle();
  return opened;
}

void main() {
  test('what is typed is named, on one line; nothing typed is said as before', () {
    expect(mailNoAddressText(_en, 'anna@'), 'The address anna@ is not complete');
    expect(mailNoAddressText(_en, 'x@y.test\nBcc: z@y.test'), 'The address x@y.test Bcc: z@y.test is not complete');
    expect(mailNoAddressText(_en, ' \n'), _en.reminderEmailNoAddress);
  });

  test('a server without the new key is read as before', () {
    final page = InvoiceMailView.fromJson({'available': false, 'recipient': '', 'reason': 'no_address'});
    final reminder = ReminderMailTarget.fromJson({'available': false, 'recipient': '', 'reason': 'no_address'});
    expect((page.reason, page.addressProblem), (InvoiceMailUnavailable.noAddress, ''));
    expect((reminder.reason, reminder.addressProblem), (ReminderMailUnavailable.noAddress, ''));
  });

  testWidgets('half an address is named, corrected on the customer\'s record, and the invoice can be sent', (tester) async {
    await _open(tester, email: 'anna@');
    expect(find.text('The address anna@ is not complete'), findsOneWidget);
    expect(_key('invoice-email-send'), findsNothing);
    await tester.tap(_key('invoice-email-address'));
    await tester.pumpAndSettle();
    expect(find.text(_en.billingCustomerEditTitle), findsOneWidget, reason: 'the record opens, where it is entered');
    final field = find.byWidgetPredicate((w) => w is EditableText && w.controller.text == 'anna@');
    await tester.ensureVisible(field);
    await tester.enterText(field, 'anna@weiss.test');
    await tester.tap(_key('billing-customer-save'));
    await tester.pumpAndSettle();
    expect(find.text(_en.reminderEmailTo('anna@weiss.test')), findsOneWidget);
    expect(_key('invoice-email-send'), findsOneWidget);
    expect(_key('invoice-email-address'), findsNothing);
  });

  testWidgets('a billing record without an address leads there too', (tester) async {
    await _open(tester, email: '');
    expect(find.text(_en.reminderEmailNoAddress), findsOneWidget);
    expect(_key('invoice-email-address'), findsOneWidget);
  });

  testWidgets('whoever may not change customers is told, and led nowhere', (tester) async {
    await _open(tester, email: 'anna@', without: WorkspacePermission.manageBillingCustomers);
    expect(find.text('The address anna@ is not complete'), findsOneWidget);
    expect(_key('invoice-email-address'), findsNothing);
  });

  testWidgets('a member the business manages: the way leads to their page, for whoever keeps the members', (tester) async {
    final opened = await _open(tester, member: _member(managed: true));
    await tester.tap(_key('invoice-email-address'));
    await tester.pumpAndSettle();
    expect(opened, [_id]);
  });

  testWidgets('the invoice of a joined record leads to the record that stays, where the server sends', (tester) async {
    await _open(tester, email: '', member: _member(managed: true), stays: 'c-2', staysEmail: '');
    await tester.tap(_key('invoice-email-address'));
    await tester.pumpAndSettle();
    expect(find.text(_en.billingCustomerEditTitle), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is EditableText && w.controller.text == 'Dresden'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is EditableText && w.controller.text == 'Leipzig'), findsNothing);
  });

  testWidgets('and to the page of the member the record was joined into', (tester) async {
    final opened = await _open(tester, email: '', member: _member(managed: true), stays: 'c-2');
    await tester.tap(_key('invoice-email-address'));
    await tester.pumpAndSettle();
    expect(opened, ['c-2']);
  });

  testWidgets('without the right to keep the members there is no way to it', (tester) async {
    await _open(tester, member: _member(managed: true), without: WorkspacePermission.manageMembers);
    expect(find.text(_en.reminderEmailNoAddress), findsOneWidget);
    expect(_key('invoice-email-address'), findsNothing);
  });

  testWidgets('a customer with an account keeps the address themselves', (tester) async {
    await _open(tester, member: _member(managed: false));
    expect(find.text(_en.mailAddressOwnAccount), findsOneWidget);
    expect(_key('invoice-email-address'), findsNothing);
  });

  testWidgets('an e-mail that left stays first, and why it cannot go again follows', (tester) async {
    await _open(
      tester,
      email: 'anna@',
      sends: [
        InvoiceMailSend(
          id: 'att-1',
          invoiceId: 'inv-1',
          kind: InvoiceMailKind.first,
          state: ReminderMailState.accepted,
          recipient: 'old@weiss.test',
          finishedAt: DateTime.utc(2026, 3, 4, 10),
        ),
      ],
    );
    expect(find.textContaining('old@weiss.test'), findsOneWidget, reason: 'it keeps the address it went to');
    expect(find.text('The address anna@ is not complete'), findsOneWidget);
    expect(_key('invoice-email-again'), findsNothing);
    expect(_key('invoice-email-address'), findsOneWidget);
  });

  testWidgets('while the app is being filmed what is typed is not named', (tester) async {
    await _open(tester, email: 'anna@', filming: true);
    expect(find.textContaining('anna@'), findsNothing);
    expect(find.text(_en.reminderEmailNoAddress), findsOneWidget);
  });
}
