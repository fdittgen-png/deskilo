// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3627 — the month at the desk: the statement's figures as tiles over its
// lines, every line a figure the server computed, signed as the balance —
// so the lines add up to the balance shown above them. A tile shows its own
// lines.
import 'package:deskilo/features/money/domain/account_standing.dart';
import 'package:deskilo/features/money/domain/member_account.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/money/presentation/widgets/statement_desk.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/read_probe.dart';

const _statement = Statement(
  period: '2026-05',
  subscriptionPct: 100,
  feeCents: 20000,
  includedHalfDays: 20,
  openDays: 21,
  usedHalfDays: 24,
  extraHalfDays: 4,
  overageCents: 6000,
  creditsCents: 15000,
  // 15000 − 20000 − 6000 − 1200 − 800
  balanceCents: -13000,
  accessorySupplementCents: 1200,
  deskSupplementCents: 800,
);

/// An entry of the account in the month of [_statement].
LedgerEntry _entry(String words, int cents, {LedgerKind kind = LedgerKind.charge}) => LedgerEntry(
  id: words,
  memberId: 'm-1',
  kind: kind,
  category: kind == LedgerKind.credit ? LedgerCategory.payment : LedgerCategory.service,
  amountCents: cents,
  description: words,
  period: _statement.period,
  createdAt: DateTime.utc(2026),
);

final _transfer = [_entry('Transfer', 15000, kind: LedgerKind.credit)];

Future<void> _pump(
  WidgetTester tester, {
  Statement statement = _statement,
  Size size = const Size(1440, 1200),
  bool showAccount = false,
  MemberAccount? account,
  VoidCallback? onOpenInvoices,
  List<LedgerEntry>? entries,
}) => pumpStateScreen(
  tester,
  Scaffold(
    body: StatementDesk(
      statement: statement,
      currencyCode: 'EUR',
      showAccount: showAccount,
      account: account,
      onOpenInvoices: onOpenInvoices,
      entries: entries,
    ),
  ),
  overrides: standardTestOverrides(),
  size: size,
);

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(ValueKey(key))).data!;

void main() {
  test('the lines are the statement\'s own figures and add up to its '
      'balance', () {
    final lines = statementLines(AppLocalizationsEn(), _statement);
    expect(lines.map((l) => l.id), [
      'fee',
      'overage',
      'accessories',
      'desks',
      'credits',
    ], reason: 'a supplement of zero is not a line');
    expect(
      lines.fold<int>(0, (sum, l) => sum + l.cents),
      _statement.balanceCents,
    );
  });

  testWidgets('the balance above equals the total of the lines under it; a '
      'tile shows its own lines, chosen again all of them', (tester) async {
    await _pump(tester, entries: _transfer);
    await tester.pumpAndSettle();
    final balance = tester
        .widget<Text>(find.byKey(const ValueKey('statement-desk-balance')))
        .data;
    final total = tester
        .widget<Text>(find.byKey(const ValueKey('records-total-EUR')))
        .data;
    expect(total, balance);
    expect(find.byKey(const ValueKey('statement-desk-used')), findsOneWidget);

    final en = AppLocalizationsEn();
    await tester.tap(find.byKey(const ValueKey('statement-desk-tile-credits')));
    await tester.pumpAndSettle();
    expect(
      find.text(en.ledgerCategorySubscription),
      findsOneWidget,
      reason: 'the tile keeps its label; the table shows only credits',
    );
    expect(find.text(en.billAccessorySupplements), findsNothing);

    await tester.tap(find.byKey(const ValueKey('statement-desk-tile-credits')));
    await tester.pumpAndSettle();
    expect(find.text(en.billAccessorySupplements), findsOneWidget);
  });

  testWidgets('the usage tile names its unit and the balance says owed; the '
      'tiles carry the rows\' sign', (tester) async {
    await _pump(tester);
    await tester.pump(const Duration(milliseconds: 300));
    final en = AppLocalizationsEn();
    expect(_text(tester, 'statement-desk-used'), '24 of 20 half-days');
    expect(en.statementDeskUsed(14, 36), '14 of 36 half-days');
    expect(en.statementDeskUsed(1, 1), '1 of 1 half-day');
    expect(find.text(en.statementDeskBalanceOwed), findsOneWidget);
    expect(find.text(en.statementDeskBalanceCredit), findsNothing);
    final subscription = find.descendant(
      of: find.byKey(const ValueKey('statement-desk-tile-subscription')),
      matching: find.textContaining('200'),
    );
    final row = find.descendant(
      of: find.byKey(const ValueKey('statement-desk-lines')),
      matching: find.textContaining('200'),
    );
    expect(tester.widget<Text>(subscription).data, startsWith('-'));
    expect(
      tester.widget<Text>(row.first).data,
      tester.widget<Text>(subscription).data,
      reason: 'the tile and its row use the same sign',
    );
  });

  testWidgets('a positive balance reads as a credit, a zero one as settled',
      (tester) async {
    final en = AppLocalizationsEn();
    await _pump(tester, statement: _statement.copyWith(balanceCents: 500));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(en.statementDeskBalanceCredit), findsOneWidget);
    await _pump(tester, statement: _statement.copyWith(balanceCents: 0));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(en.statementDeskBalanceSettled), findsOneWidget);
  });

  testWidgets('what was charged and what was paid stand in two figures that, with the fee, make the balance', (tester) async {
    // by hand: 100.00 + 24.70 + 50.00 = 174.70 charged, 20.00 paid, 154.70 owed
    await _pump(
      tester,
      statement: _statement.copyWith(
        feeCents: 10000, overageCents: 0, accessorySupplementCents: 0, deskSupplementCents: 0,
        creditsCents: -5470, balanceCents: -15470,
      ),
      entries: [_entry('Day pass', 2470), _entry('Massage', 5000), _entry('Cash', 2000, kind: LedgerKind.credit)],
    );
    await tester.pumpAndSettle();
    expect(_text(tester, 'statement-desk-balance'), '-€154.70');
    expect(_text(tester, 'statement-desk-charges'), '-€74.70');
    expect(_text(tester, 'statement-desk-credits'), '€20.00');
    for (final bought in ['Day pass', 'Massage', 'Cash']) {
      expect(find.text(bought), findsOneWidget);
    }
    await tester.tap(find.byKey(const ValueKey('statement-desk-tile-charges')));
    await tester.pumpAndSettle();
    expect(find.text('Massage'), findsOneWidget);
    expect(find.text('Cash'), findsNothing, reason: 'a payment is no charge');
  });

  testWidgets('an account that was not read is not shown as payments', (tester) async {
    await _pump(tester);
    await tester.pumpAndSettle();
    expect(_text(tester, 'statement-desk-credits'), '—');
    expect(find.textContaining(AppLocalizationsEn().statementDeskLedgerUnread), findsWidgets);
  });

  testWidgets('a month with only the subscription shows no table '
      'repeating the tiles', (tester) async {
    await _pump(
      tester,
      statement: _statement.copyWith(
        overageCents: 0,
        accessorySupplementCents: 0,
        deskSupplementCents: 0,
        creditsCents: 0,
        balanceCents: -20000,
      ),
      entries: const [],
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('statement-desk-lines')), findsNothing);
    expect(
      find.byKey(const ValueKey('statement-desk-no-movements')),
      findsOneWidget,
    );
  });

  testWidgets('at phone width the tiles read whole and nothing overflows', (
    tester,
  ) async {
    await _pump(tester, size: const Size(390, 844));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(_text(tester, 'statement-desk-used'), '24 of 20 half-days');
  });

  // #5222 -- the May statement of a member whose March invoice is still open: the month is settled, the account
  // is not, and the desk says both, each of its own scope.
  group('#5222 the month and the account across months', () {
    const settledMonth = Statement(
      period: '2026-05',
      subscriptionPct: 100,
      feeCents: 0,
      includedHalfDays: 0,
      openDays: 21,
      usedHalfDays: 0,
      extraHalfDays: 0,
      overageCents: 0,
      creditsCents: 0,
      balanceCents: 0,
    );
    MemberAccount account({int credit = 0, List<int> open = const [], int refunds = 0}) {
      final openTotal = open.fold<int>(0, (a, b) => a + b);
      return MemberAccount(
        creditCents: credit,
        openInvoices: [
          for (final (i, cents) in open.indexed)
            (
              invoiceId: 'inv-$i',
              number: 'PRACTICE-2026-03-$i',
              period: '2026-03',
              totalCents: cents,
              paidCents: 0,
              remainingCents: cents,
            ),
        ],
        openTotalCents: openTotal,
        refundsDueCents: refunds,
        netPositionCents: credit + refunds - openTotal,
      );
    }

    test('the standing is read from the account, never from the month', () {
      expect(accountStandingOf(null), AccountStanding.unknown);
      expect(accountStandingOf(account(open: [327800])), AccountStanding.owes);
      expect(accountStandingOf(account(credit: 327800, open: [327800])), AccountStanding.coveredByCredit);
      expect(accountStandingOf(account(credit: 5000)), AccountStanding.inFavour);
      expect(accountStandingOf(account(refunds: 1200)), AccountStanding.inFavour);
      expect(accountStandingOf(account()), AccountStanding.settled);
    });

    for (final size in const [Size(390, 844), Size(1366, 900)]) {
      testWidgets('a settled month with an older invoice open says both (${size.width.toInt()} wide)',
          (tester) async {
        final en = AppLocalizationsEn();
        var opened = 0;
        await _pump(
          tester,
          statement: settledMonth,
          size: size,
          showAccount: true,
          account: account(open: [327800]),
          onOpenInvoices: () => opened++,
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        expect(find.text(en.statementDeskBalanceSettled), findsOneWidget);
        expect(en.statementDeskBalanceSettled, startsWith('This month'), reason: 'the note is the month\'s');
        expect(find.text(en.statementDeskAccountOwes(1)), findsOneWidget);
        expect(_text(tester, 'statement-desk-account'), contains('3,278.00'));
        expect(_text(tester, 'statement-desk-account'), startsWith('-'));
        // no quota and no subscription: no tile says 0 of 0 or a zero fee
        expect(find.byKey(const ValueKey('statement-desk-used')), findsNothing);
        expect(find.byKey(const ValueKey('statement-desk-tile-subscription')), findsNothing);
        await tester.ensureVisible(find.byKey(const ValueKey('statement-desk-tile-account')));
        await tester.tap(find.byKey(const ValueKey('statement-desk-tile-account')));
        await tester.pump();
        expect(opened, 1, reason: 'the open invoices are one tap away');
      });
    }

    testWidgets('an overpayment, a genuine zero and an unread account each say their own', (tester) async {
      final en = AppLocalizationsEn();
      await _pump(tester, statement: settledMonth, showAccount: true, account: account(credit: 5000));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(en.statementDeskAccountInFavour), findsOneWidget);

      await _pump(tester, statement: settledMonth, showAccount: true, account: account());
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(en.statementDeskAccountSettled), findsOneWidget);

      var opened = 0;
      await _pump(tester, statement: settledMonth, showAccount: true, onOpenInvoices: () => opened++);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(en.statementDeskAccountUnknown), findsOneWidget, reason: 'never read as settled');
      expect(find.text(en.statementDeskAccountSettled), findsNothing);
      await tester.tap(find.byKey(const ValueKey('statement-desk-tile-account')), warnIfMissed: false);
      await tester.pump();
      expect(opened, 0, reason: 'nothing open is known: nothing to open');
    });

    testWidgets('without the account the month stands alone, as before', (tester) async {
      await _pump(tester, statement: settledMonth);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const ValueKey('statement-desk-account')), findsNothing);
    });
  });
}
