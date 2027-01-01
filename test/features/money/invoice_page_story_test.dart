// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the invoice page tells happened: only what the app read. An invoice of
// a customer without an account never claims that the customer sees it; an
// e-mail is told once it left; a day ahead stands with its own day; the
// amounts say that they include the tax where they do.
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/core/time/business_day.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/events/providers/decidable_requests_provider.dart';
import 'package:deskilo/features/money/application/unassigned_money.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/domain/invoice_mail.dart';
import 'package:deskilo/features/money/domain/reminder_mail.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_reads.dart';
import 'package:deskilo/features/money/providers/invoice_mail_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/test_workspace_context.dart' show testReadyWorkspaceContext;

final _issued = Invoice(
  id: 'i-1',
  workspaceId: 'ws-1',
  memberId: 'exemple',
  number: '2026-0063',
  issuedAt: DateTime(2026, 12, 21),
  title: 'December',
  lines: const [
    InvoiceLine(label: 'Desk', amountCents: 12000, vatPercent: 20),
    InvoiceLine(label: 'Deposit', amountCents: 2000),
  ],
  totalCents: 14000,
  currency: 'EUR',
  memberName: 'Exemple',
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: 'Owner',
  signature: 'sig',
  dueOn: DateTime(2027, 1, 5),
);

InvoiceMailSend _send(ReminderMailState state, int day, {DateTime? at}) => InvoiceMailSend(
  id: 's-$day',
  invoiceId: 'i-1',
  kind: InvoiceMailKind.first,
  state: state,
  recipient: 'ana@customer.test',
  finishedAt: at ?? DateTime(2026, 12, day, 10),
);

const _reachable = InvoiceMailView(available: true, recipient: 'ana@customer.test');

/// The page of [invoice]; [account] says whether its customer signs in;
/// an unread e-mail state ([mail]) fails its read.
Future<void> _pump(
  WidgetTester tester, {
  Invoice? invoice,
  bool account = false,
  InvoiceMailView? mail = _reachable,
  bool mailOn = true,
  bool paid = false,
  DateTime? now,
  Override? business,
  Size size = const Size(390, 2400),
  double textScale = 1,
}) async {
  final shown = invoice ?? _issued;
  await pumpApp(
    tester,
    InvoicePage(invoiceId: shown.id),
    overrides: [
      ?business,
      clockProvider.overrideWithValue(FixedClock(now ?? DateTime(2026, 12, 23, 12))), realClockProvider.overrideWithValue(FixedClock(now ?? DateTime(2026, 12, 23, 12))),
      enabledFeatureKeysProvider.overrideWithValue({if (mailOn) invoiceEmailKey}),
      workspaceMembersProvider.overrideWith(
        (ref) async => [
          Member(
            id: 'exemple',
            workspaceId: 'ws-1',
            userId: account ? 'u-1' : '',
            isAdmin: false,
            isOwner: false,
            status: MemberStatus.active,
          ),
        ],
      ),
      invoiceMailViewProvider.overrideWith(
        (ref, key) async => mail ?? (throw StateError('unreadable')),
      ),
      invoicesProvider.overrideWith((ref) async => [shown]),
      invoiceMatchesProvider.overrideWith(
        (ref) async => {
          if (paid)
            'i-1': InvoiceMatch(
              invoiceId: 'i-1',
              paidCents: 14000,
              resolution: 'exact',
              matchedAt: DateTime(2026, 12, 21),
            ),
        },
      ),
      invoiceRemindersProvider.overrideWith((ref) async => const {}),
      dunningRulesProvider.overrideWith((ref) async => const DunningRules()),
      dunningHoldsProvider.overrideWith((ref) async => const {}),
      invoiceTransmissionsProvider.overrideWith((ref) async => const {}),
      eventsProvider.overrideWith((ref) async => const []),
      decidableRequestIdsProvider.overrideWithValue(const {}),
      unassignedMoneyProvider.overrideWith(
        (ref) async => const UnassignedMoney(currency: 'EUR', paymentsOf: {}),
      ),
    ],
    size: size,
    textScale: textScale,
  );
  await tester.pumpAndSettle();
}

Finder _story(String text) => find.descendant(
  of: find.byKey(const ValueKey('invoice-page-story')),
  matching: find.text(text),
);

void main() {
  const unsent = 'Issued, not sent by e-mail yet';
  final send = find.byKey(const ValueKey('invoice-email-send'));

  testWidgets('without an account and unsent, nothing says the customer sees it', (tester) async {
    await _pump(tester);
    expect(find.textContaining('sees it'), findsNothing);
    expect(find.textContaining('In the account'), findsNothing);
    expect(_story(unsent), findsOneWidget);
    expect(send, findsOneWidget, reason: 'the one way of sending, beside it');
  });

  testWidgets('with an account, the story names the account', (tester) async {
    await _pump(tester, account: true);
    expect(_story('Issued'), findsOneWidget);
    expect(_story('In the account of Exemple'), findsOneWidget);
    expect(_story(unsent), findsNothing);
  });

  testWidgets('an e-mail that left stands with its day', (tester) async {
    await _pump(
      tester,
      mail: InvoiceMailView(available: true, sends: [_send(ReminderMailState.accepted, 22)]),
    );
    expect(_story('Issued'), findsOneWidget);
    expect(_story('Sent by e-mail'), findsOneWidget);
    expect(_story('Dec 22'), findsOneWidget);
    expect(_story('Sent again by e-mail'), findsNothing);
  });

  testWidgets('sent again: the first and the last day', (tester) async {
    await _pump(
      tester,
      mail: InvoiceMailView(
        available: true,
        sends: [
          _send(ReminderMailState.refused, 23),
          _send(ReminderMailState.delivered, 22),
          _send(ReminderMailState.accepted, 21),
        ],
      ),
    );
    final first = tester.getTopLeft(_story('Sent by e-mail'));
    final last = tester.getTopLeft(_story('Sent again by e-mail'));
    expect(first.dy, lessThan(last.dy));
    expect(_story('Dec 22'), findsOneWidget);
    expect(_story('Dec 23'), findsNothing, reason: 'the refused one never left');
  });

  // An e-mail and a cancellation of one day have an hour each: they are told in the order they happened, and with the day of
  // the business, on a device in any zone. Both happen here in the first hour of 22 December in Paris.
  testWidgets('an e-mail of the day it was cancelled is told in its order', (tester) async {
    for (final (mailed, before) in [(DateTime.utc(2026, 12, 21, 23, 10), true), (DateTime.utc(2026, 12, 21, 23, 50), false)]) {
      await tester.pumpWidget(const SizedBox());
      await _pump(
        tester,
        invoice: _issued.copyWith(voidedAt: onBusinessClock(DateTime.utc(2026, 12, 21, 23, 30), 'Europe/Paris')),
        mail: InvoiceMailView(available: true, sends: [_send(ReminderMailState.accepted, 22, at: mailed)]),
        business: testReadyWorkspaceContext(),
      );
      final cancelled = _story('Cancelled as issued by mistake · not replaced yet');
      expect(tester.getTopLeft(_story('Sent by e-mail')).dy < tester.getTopLeft(cancelled).dy, before, reason: '$mailed');
      expect(_story('Dec 22'), findsNWidgets(2), reason: 'both have the day of the business');
    }
  });

  testWidgets('an e-mail nobody confirmed is neither sent nor unsent', (tester) async {
    await _pump(
      tester,
      mail: InvoiceMailView(available: true, sends: [_send(ReminderMailState.unconfirmed, 22)]),
    );
    expect(_story('Issued'), findsOneWidget);
    expect(_story('Sent by e-mail'), findsNothing);
    expect(_story(unsent), findsNothing);
  });

  testWidgets('no claim while the state is unreadable or the feature off', (tester) async {
    await _pump(tester, mail: null);
    expect(_story('Issued'), findsOneWidget);
    expect(_story(unsent), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, mailOn: false);
    expect(_story('Issued'), findsOneWidget);
    expect(_story(unsent), findsNothing);
  });

  testWidgets('paid at the counter: issued and paid, nothing to send', (tester) async {
    await _pump(tester, paid: true);
    expect(_story('Issued'), findsOneWidget);
    expect(_story('Paid'), findsOneWidget);
    expect(_story(unsent), findsNothing);
  });

  testWidgets('the awaited line has its own day; the due day is today', (tester) async {
    await _pump(tester);
    expect(_story('Due Jan 5'), findsOneWidget);
    expect(_story('Jan 5'), findsOneWidget);
    expect(_story('Today'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, now: DateTime(2027, 1, 5, 12));
    expect(_story('Today'), findsOneWidget);
    expect(_story('Jan 5'), findsNothing);
  });

  testWidgets('the amounts say that they include the tax, where they do', (tester) async {
    await _pump(tester);
    expect(find.text('Amounts include VAT'), findsOneWidget);
    Future<void> lines(List<InvoiceLine> of) async {
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, invoice: _issued.copyWith(lines: of));
    }

    await lines(const [InvoiceLine(label: 'Desk', amountCents: 14000)]);
    expect(find.textContaining('Amounts include'), findsNothing, reason: 'no tax');
    await lines(const [
      InvoiceLine(label: 'Desk', amountCents: 14000, netCents: 14000, taxCents: 1200),
    ]);
    expect(find.textContaining('Amounts include'), findsNothing, reason: 'shown before tax');
    await lines(const [
      InvoiceLine(label: 'Desk', amountCents: 14000, netCents: 12800, taxCents: 1200),
    ]);
    expect(find.text('Amounts include sales tax'), findsOneWidget);
  });

  for (final (width, scale) in [(390.0, 1.0), (768.0, 1.0), (1440.0, 1.0), (390.0, 2.0)]) {
    testWidgets('unsent, at ${width.toInt()} px and text ${scale * 100} %', (tester) async {
      await _pump(tester, size: Size(width, 3000), textScale: scale);
      expect(tester.takeException(), isNull);
      expect(_story(unsent), findsOneWidget);
      expect(send, findsOneWidget);
    });
  }
}
