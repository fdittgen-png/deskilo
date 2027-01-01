// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The owner's own money on the page of the movements: put in with money in, taken out with money out, with the account
// the books keep it on or the way to choose one; a movement set aside as private before; the same as last time; undone.
import 'dart:async';

import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/application/bank_own_money_commands.dart';
import 'package:deskilo/features/money/domain/bank/bank_match.dart' show BankWorkList;
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/presentation/accounting_export_refusals.dart' show BookStep, booksStepPath;
import 'package:deskilo/features/money/presentation/money_refusal_words.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_own_money.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_review_sending.dart' show BankReviewPage;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'bank_entries_page.dart';

/// The account of a sole trader.
const _trader = BankOwnAccount(asked: true, code: '108000', name: "Compte de l'exploitant");

/// Books, and answers with a status this version does not know, as a newer server may.
class _Wordless extends BankOwnMoneyCommands {
  const _Wordless(super._repository);

  @override
  Future<BankLineStatus?> book(StoredBankLine line, {required String note, required String requestId}) async {
    await super.book(line, note: note, requestId: requestId);
    return null;
  }
}

void main() {
  late BankEntriesPage page;

  // 1 and 3: the owner puts 5,000.00 in, in September and in October; 2: 800.00 out; 4: a card payment set aside as private.
  setUp(() async {
    registerMoneyRefusals();
    page = await BankEntriesPage.of(const [
      (cents: 500000, month: 9, iban: 'FR1', text: 'Owner'),
      (cents: -80000, month: 10, iban: 'FR1', text: 'Owner'),
      (cents: 500000, month: 10, iban: 'FR1', text: 'Owner'),
      (cents: -4200, month: 10, iban: '', text: 'Bookshop'),
    ]);
    page.bank.ownMoneyAccount = ({required isMoneyIn, required day}) async => _trader;
    await page.bank.setAside((await page.line(4)).id, kind: BankSetAsideKind.private, note: '', requestId: 'aside');
  });

  /// Opens the page of own money of movement [position], from the ends that are no invoice.
  Future<void> openOwn(WidgetTester tester, int position) async {
    await page.open(tester, position);
    await page.press(tester, 'bank-not-invoice');
    await page.press(tester, 'bank-match-own-money');
  }

  /// What the books hold of the bank: own money in (true) or out (false), and the cents; an undoing is below zero.
  List<(bool?, int)> books() => [
    for (final e in page.money.bankEntries) (e.ownMoneyIn, e.undoesId == null ? e.amountCents : -e.amountCents),
  ];

  testWidgets('money in is booked as own money put in, on the account of the books and with the note', (tester) async {
    await page.pump(tester);
    await page.open(tester, 1);
    await page.press(tester, 'bank-not-invoice');
    expect(find.text('Own money put in'), findsOneWidget);
    expect(find.text('Own money taken out'), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('bank-ends-note')), 'for the new desks');
    await page.press(tester, 'bank-match-own-money');
    expect(find.textContaining('no income and no cost'), findsOneWidget);
    expect(find.text("In the books it goes to the account 108000 Compte de l'exploitant."), findsOneWidget);
    expect(books(), isEmpty, reason: 'nothing is booked before the button is pressed');
    expect(find.text('Book €5,000.00 as Own money put in'), findsOneWidget);
    await page.press(tester, 'bank-own-book');
    final booked = (await page.line(1)).booked.entries.single;
    expect((booked.kind, booked.amountCents, booked.note, booked.categoryId), (BankEntryKind.own, 500000, 'for the new desks', null));
    expect(books(), [(true, 500000)]);
    expect(page.money.ledger, isEmpty, reason: 'it is no payment of a customer');
    expect(find.byKey(const ValueKey('bank-ends')), findsNothing, reason: 'both pages are closed');
    expect(find.textContaining('Booked as Own money put in'), findsWidgets);
  });

  testWidgets('money out is taken out, and undone from the movement with a reason', (tester) async {
    await page.pump(tester);
    await openOwn(tester, 2);
    await page.press(tester, 'bank-own-book');
    expect((await page.line(2)).status, BankLineStatus.reconciled);
    expect(find.textContaining('Booked as Own money taken out'), findsWidgets);
    final entry = (await page.line(2)).booked.entries.single;
    await page.open(tester, 2);
    await page.press(tester, 'bank-entry-undo-${entry.id}');
    expect(find.text('Undo €800.00 as Own money taken out?'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('bank-entry-undo-reason')), 'it was the rent');
    await page.press(tester, 'bank-entry-undo-confirm');
    expect((await page.line(2)).status, BankLineStatus.open);
    expect(books(), [(false, 80000), (false, -80000)]);
  });

  testWidgets('while no account is chosen the page says so, and no account is named', (tester) async {
    page.bank.ownMoneyAccount = ({required isMoneyIn, required day}) async => const BankOwnAccount(asked: true);
    await page.pump(tester);
    await openOwn(tester, 1);
    expect(find.byKey(const ValueKey('bank-own-no-account')), findsOneWidget);
    expect(find.byKey(const ValueKey('bank-own-choose-account')), findsNothing, reason: 'the accounts are closed to this person');
    expect(find.byKey(const ValueKey('bank-own-account')), findsNothing);
    await page.press(tester, 'bank-own-book');
    expect(books(), [(true, 500000)], reason: 'the movement is explained; the books wait for the account');
  });

  testWidgets('a business that keeps no books here is asked for no account', (tester) async {
    page.bank.ownMoneyAccount = ({required isMoneyIn, required day}) async => const BankOwnAccount(asked: false);
    await page.pump(tester);
    await openOwn(tester, 1);
    expect(find.byKey(const ValueKey('bank-own-no-account')), findsNothing);
    expect(find.byKey(const ValueKey('bank-own-account')), findsNothing);
    expect(find.byKey(const ValueKey('bank-own-book')), findsOneWidget);
  });

  testWidgets('an account that could not be read is said with a way to try again', (tester) async {
    var fails = true;
    page.bank.ownMoneyAccount = ({required isMoneyIn, required day}) async => fails ? throw StateError('away') : _trader;
    await page.pump(tester);
    await openOwn(tester, 1);
    expect(find.byKey(const ValueKey('bank-own-account-failed')), findsOneWidget);
    fails = false;
    await page.press(tester, 'inline-banner-action');
    expect(find.textContaining('108000'), findsOneWidget);
  });

  testWidgets('one set aside as private becomes own money alone; the others stay as they were', (tester) async {
    await page.bank.setAside((await page.line(2)).id, kind: BankSetAsideKind.private, note: '', requestId: 'aside2');
    await page.pump(tester);
    expect(books(), isEmpty, reason: 'nothing is booked by itself');
    await page.open(tester, 4);
    expect(find.byKey(const ValueKey('bank-own-was-private')), findsOneWidget);
    await page.press(tester, 'bank-own-book');
    expect((await page.line(4)).booked.entries.single.kind, BankEntryKind.own);
    expect((await page.line(4)).setAside, isNull);
    expect((await page.line(2)).setAside?.kind, BankSetAsideKind.private);
    expect(books(), [(false, 4200)]);
  });

  testWidgets('one set aside as private is still reopened with a reason, and one of another kind at once', (tester) async {
    await page.bank.setAside((await page.line(2)).id, kind: BankSetAsideKind.tax, note: '', requestId: 'aside2');
    await page.pump(tester);
    await page.open(tester, 4);
    await page.press(tester, 'bank-own-reopen');
    await tester.enterText(find.byKey(const ValueKey('bank-undo-reason')), 'a book for the business');
    await page.press(tester, 'bank-undo-confirm');
    expect((await page.line(4)).status, BankLineStatus.open);
    await page.open(tester, 2);
    expect(find.byKey(const ValueKey('bank-own')), findsNothing);
    expect(find.text('Reopen this movement?'), findsOneWidget);
    expect(books(), isEmpty);
  });

  testWidgets('own money like last time is booked by one press that says the amount and what it is', (tester) async {
    await page.bank.bookOwnMoney((await page.line(1)).id, note: '', requestId: 'first');
    await page.pump(tester);
    expect(find.textContaining('As last time (Sep 21, 2026): Own money put in'), findsOneWidget);
    await page.press(tester, 'bank-last-time-${(await page.line(3)).id}');
    expect((await page.line(3)).booked.entries.single.kind, BankEntryKind.own);
    expect((await page.line(2)).status, BankLineStatus.open, reason: 'the money out of the same account is another thing');
    expect(books(), [(true, 500000), (true, 500000)]);
  });

  testWidgets('a closed period is said on the page, and the next try books once', (tester) async {
    page.bank.booksClosedThrough = DateTime.utc(2026, 10, 31);
    await page.pump(tester);
    await openOwn(tester, 1);
    await page.press(tester, 'bank-own-book');
    expect(find.textContaining('closed period'), findsOneWidget);
    expect(books(), isEmpty);
    page.bank.booksClosedThrough = null;
    await page.press(tester, 'bank-own-book');
    expect(books(), [(true, 500000)]);
  });

  testWidgets('an answer without a known status is looked up on the movement, which is booked once', (tester) async {
    await page.pump(tester);
    final line = await page.line(1);
    final said = <String?>[];
    unawaited(showBankOwnMoney(
      tester.element(find.byType(Scaffold).first),
      line: line,
      cents: line.amountCents,
      commands: _Wordless(page.bank),
      page: BankReviewPage(
        open: const [],
        readAgain: () async => BankWorkList([await page.line(1)], const [], windowDays: 5),
        onSettled: said.add,
      ),
    ));
    await tester.pumpAndSettle();
    await page.press(tester, 'bank-own-book');
    expect(find.byKey(const ValueKey('bank-own')), findsNothing);
    expect(said, ['Booked as Own money put in']);
    expect(books(), [(true, 500000)]);
  });

  testWidgets('the page fits a phone with text twice as large', (tester) async {
    page.bank.ownMoneyAccount = ({required isMoneyIn, required day}) async => const BankOwnAccount(asked: true);
    await page.pump(tester, size: const Size(390, 844), scale: 2);
    await openOwn(tester, 1);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byKey(const ValueKey('bank-own-book'))).height, greaterThanOrEqualTo(48));
  });

  testWidgets('without an account the way leads to the accounts, and the chosen one is read on the way back', (tester) async {
    var account = const BankOwnAccount(asked: true);
    page.bank.ownMoneyAccount = ({required isMoneyIn, required day}) async => account;
    String? opened;
    await page.pump(
      tester,
      more: [
        enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.moneyTab, WorkspaceFeature.accountingBook}),
        myPermissionsProvider.overrideWithValue(const {WorkspacePermission.viewFinances}),
      ],
      router: (home) => GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => home),
          GoRoute(
            path: Routes.bookChart,
            builder: (context, state) {
              opened = state.uri.toString();
              return TextButton(
                key: const ValueKey('chosen'),
                onPressed: () {
                  account = _trader;
                  context.pop();
                },
                child: const Text('chosen'),
              );
            },
          ),
        ],
      ),
    );
    await openOwn(tester, 1);
    await page.press(tester, 'bank-own-choose-account');
    expect(opened, booksStepPath(BookStep.accounts));
    await page.press(tester, 'chosen');
    expect(find.textContaining('108000'), findsOneWidget);
    expect(find.byKey(const ValueKey('bank-own-no-account')), findsNothing);
  });
}
