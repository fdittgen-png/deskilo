// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The review of a movement in: an invoice is chosen once, what it takes and
// what is left is read, and it is confirmed from inside. A failure, a silence
// and an amount that changed each leave the review open and say what is next.
import 'dart:async';

import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/format/amount_input.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/ui/amount_field.dart';
import 'package:deskilo/features/money/domain/bank/bank_match.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_lines_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// An open invoice of [total] cents of the customer [member].
Invoice _invoice(String number, int total, {String member = 'm1', String name = 'Demo Member'}) => Invoice(
  id: 'id-$number',
  workspaceId: 'ws-1',
  memberId: member,
  number: number,
  issuedAt: DateTime.utc(2026, 10, 2),
  title: number,
  lines: const [],
  totalCents: total,
  currency: 'EUR',
  memberName: name,
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: 'Space',
  signature: '',
);

/// The Demo's bank with a hand on what a split answers.
class _Bank extends FakeBankStatementRepository {
  _Bank({required super.money, required super.today});

  final requests = <String>[];

  /// Answers that nothing was sent, without a word why.
  bool declines = false;

  /// A server that lists no parts: the movement names its one invoice alone.
  bool older = false;

  /// Holds back what is read until it is completed.
  Completer<void>? quietReads;

  @override
  Future<List<StoredBankLine>> fetchLines(String statementId) async => [
    if (quietReads case final quiet?) ...await quiet.future.then((_) => const <StoredBankLine>[]),
    for (final l in await super.fetchLines(statementId)) if (older) l.copyWith(allocated: (parts: const [], creditLeft: null, leftOnLine: 0)) else l,
  ];

  /// Answers lost on the way after the split was made.
  int losses = 0;

  /// Holds the answer back until it is completed.
  Completer<void>? silence;

  @override
  Future<BankLineStatus?> allocateLine(
    String lineId, {
    required List<BankSplitPart> parts,
    required String note,
    required String requestId,
  }) async {
    requests.add(requestId);
    if (declines) return null;
    final status = await super.allocateLine(lineId, parts: parts, note: note, requestId: requestId);
    if (losses-- > 0) throw StateError('the connection was lost');
    await silence?.future;
    return status;
  }
}

void main() {
  late DemoMoney money;
  late _Bank bank;
  late StoredBankStatement statement;

  Finder key(String k) => find.byKey(ValueKey(k));
  final confirm = key('bank-match-confirm');

  /// Opens the list over [invoices] with one movement in of [cents] per text of [texts].
  /// Shows the page with one movement per text; a tap on a movement opens the review (showBankSplitReview).
  Future<void> open(
    WidgetTester tester,
    List<Invoice> invoices, {
    int cents = 15000,
    List<String> texts = const ['transfer'],
    Size size = const Size(1200, 2400),
    bool panes = false,
    DateTime? now,
    String? formats,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    money = (now == null ? DemoMoney() : DemoMoney(clock: () => now))..invoices.addAll(invoices);
    bank = _Bank(money: money, today: DateTime.utc(2026, 10, 26));
    final result = await bank.importStatement(
      'ws-1',
      statement: BankStatement(
        format: BankFileFormat.camt054,
        account: 'FR7630006000011234567890189',
        currency: 'EUR',
        lines: [
          for (final (i, text) in texts.indexed)
            BankLine(
              position: i + 1,
              bookingDate: DateTime.utc(2026, 10, 20),
              valueDate: DateTime.utc(2026, 10, 20),
              amountCents: cents,
              currency: 'EUR',
              transactionId: 'T$i',
              remittance: text,
            ),
        ],
      ),
      sourceSha256: 'c' * 64,
      fileName: 'm.xml',
    );
    statement = (await bank.fetchStatements('ws-1')).singleWhere((s) => s.id == result.statementId);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bankStatementRepositoryProvider.overrideWithValue(bank),
          if (formats != null) appFormatProvider.overrideWithValue(AppFormat(locale: formats, currencyCode: 'EUR')),
          invoicesProvider.overrideWith((ref) async => [...invoices]),
          invoiceMatchesProvider.overrideWith((ref) async => {...money.invoiceMatchesStore}),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: BankLinesView(
              workspaceId: 'ws-1',
              statement: statement,
              canMatch: true,
              canReconcile: false,
              panes: panes,
              answerWait: const Duration(seconds: 3),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<StoredBankLine> line([int at = 0]) async => (await bank.fetchLines(statement.id))[at];

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  Future<void> tapLine(WidgetTester tester, [int at = 0]) async => tap(tester, key('bank-line-tile-${(await line(at)).id}'));

  final forty = [for (var i = 10; i < 50; i++) _invoice('N$i', 20000 + i, member: 'm$i', name: 'Customer $i')];

  for (final (size, panes) in [(const Size(390, 844), false), (const Size(1440, 900), true)]) {
    testWidgets('an invoice low among 40 is read in the review without scrolling, at ${size.width.toInt()}', (tester) async {
      await open(tester, forty, size: size, panes: panes);
      if (!panes) await tapLine(tester);
      final tile = key(panes ? 'bank-candidate-id-N49' : 'bank-match-invoice-id-N49');
      await tester.scrollUntilVisible(
        tile,
        400,
        scrollable: find.descendant(of: panes ? key('bank-candidates') : find.byType(SingleChildScrollView), matching: find.byType(Scrollable)).first,
      );
      await tap(tester, tile);
      expect(key('bank-review-amount-id-N49').hitTestable(), findsOneWidget);
      expect(key('bank-match-invoice-id-N10'), findsNothing, reason: 'no second list');
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'bank-review');
      expect(find.text('€200.49 open, €150.00 applied, €50.49 still due'), findsOneWidget);
      expect(find.text('Confirm €150.00 partial payment'), findsOneWidget);
      expect(find.text('The rest stays open: €50.49'), findsOneWidget);
    });
  }

  testWidgets('two invoices that add up exactly are proposed, and one Confirm books both', (tester) async {
    await open(tester, [_invoice('INV-1', 10000), _invoice('INV-2', 5000)], texts: ['INV-1 and INV-2']);
    await tapLine(tester);
    expect(find.text('Confirm €150.00 for 2 invoices'), findsOneWidget);
    await tap(tester, confirm);
    expect(key('bank-review'), findsNothing);
    expect(find.text('Settles INV-1, INV-2'), findsOneWidget);
    expect([for (final a in (await line()).allocations) a.amountCents], [10000, 5000]);
  });

  testWidgets('without an exact set nothing is chosen, and each invoice says why it fits', (tester) async {
    await open(tester, [_invoice('INV-1', 15000), _invoice('INV-2', 15000, member: 'm2')], texts: ['rent']);
    await tapLine(tester);
    expect(key('bank-review'), findsNothing);
    expect(find.textContaining('Amount equal, 18 days apart'), findsNWidgets(2));
    expect(find.descendant(of: key('bank-movement-facts'), matching: find.text('rent')), findsOneWidget);
  });

  testWidgets('customers with similar names are two groups; another customer clears the parts', (tester) async {
    await open(tester, [
      _invoice('A1', 9000, name: 'Anna Berg'),
      _invoice('B1', 9000, member: 'm2', name: 'Anna Berg'),
      _invoice('B2', 9000, member: 'm2', name: 'Anna Berg'),
    ]);
    await tapLine(tester);
    await tester.enterText(key('bank-invoice-search'), 'berg');
    await tester.pumpAndSettle();
    expect(key('bank-customer-group-m1'), findsOneWidget);
    expect(key('bank-customer-group-m2'), findsOneWidget);
    await tap(tester, key('bank-match-invoice-id-B1'));
    await tap(tester, key('bank-review-add'));
    expect(key('bank-match-invoice-id-A1'), findsOneWidget, reason: 'an invoice of any customer can join');
    await tap(tester, key('bank-match-invoice-id-B2'));
    expect(find.text('Confirm €150.00 for 2 invoices'), findsOneWidget);
    await tap(tester, key('bank-review-change-customer'));
    await tap(tester, key('bank-review-customer-m1'));
    expect(key('bank-match-invoice-id-B1'), findsNothing);
    await tap(tester, key('bank-match-invoice-id-A1'));
    expect(key('bank-review-part-id-B1'), findsNothing);
  });

  testWidgets('more than is due stays as credit, and what is left opens the same review', (tester) async {
    await open(tester, [_invoice('A', 10000), _invoice('B', 5000), _invoice('C', 7000)]);
    await tapLine(tester);
    await tap(tester, key('bank-match-invoice-id-A'));
    expect(find.text('€50.00 stays as credit of the customer'), findsOneWidget);
    await tap(tester, confirm);
    expect(find.text('Settles A, €50.00 left as credit'), findsOneWidget);
    expect((await line()).creditLeftCents, 5000);
    await tapLine(tester);
    expect(find.text('Allocate remaining €50.00'), findsOneWidget);
    await tap(tester, key('bank-allocations-match'));
    await tap(tester, key('bank-match-invoice-id-C'));
    expect(find.text('Confirm €50.00 partial payment'), findsOneWidget);
    await tap(tester, confirm);
    expect((await line()).creditLeftCents, 0);
  });

  testWidgets('after a reload the line, the invoices and the account show the same amounts', (tester) async {
    await open(tester, [_invoice('A', 10000), _invoice('B', 5000)]);
    await tapLine(tester);
    await tap(tester, key('bank-match-invoice-id-A'));
    await tap(tester, key('bank-review-add'));
    await tap(tester, key('bank-match-invoice-id-B'));
    await tester.enterText(key('bank-review-amount-id-B'), '30');
    await tester.pumpAndSettle();
    expect(find.text('€20.00 stays as credit of the customer'), findsOneWidget);
    await tap(tester, confirm);
    final now = await line();
    expect([for (final a in now.allocations) (a.number, a.amountCents, a.stillDueCents)], [('A', 10000, 0), ('B', 3000, 2000)]);
    expect(now.creditLeftCents, 2000);
    final owed = openInvoices(money.invoices, money.invoiceMatchesStore);
    expect([for (final i in owed) (i.number, i.dueCents)], [('B', 2000)]);
    expect(money.ledger.single.amountCents, 15000, reason: 'the receipt is one credit on the account');
  });

  testWidgets('the account of the customer, read again, shows what the line and the invoices show', (tester) async {
    // Read in the month after the receipt: within it a payment still waits for the invoice of that month.
    await open(tester, [_invoice('A', 10000), _invoice('B', 5000)], now: DateTime.utc(2026, 11, 5));
    await tapLine(tester);
    await tap(tester, key('bank-match-invoice-id-A'));
    await tap(tester, key('bank-review-add'));
    await tap(tester, key('bank-match-invoice-id-B'));
    await tester.enterText(key('bank-review-amount-id-B'), '30');
    await tester.pumpAndSettle();
    await tap(tester, confirm);
    final account = await money.accountQueries.fetchMemberAccount('m1');
    final now = await line();
    expect(account.creditCents, now.creditLeftCents);
    expect(
      [for (final i in account.openInvoices) (i.number, i.paidCents, i.remainingCents)],
      [for (final a in now.allocations) if (a.stillDueCents > 0) (a.number, a.amountCents, a.stillDueCents)],
    );
    expect(account.openTotalCents, 2000);
  });

  testWidgets('a match that waits for a second approval says so, not that it settles', (tester) async {
    await open(tester, [_invoice('A', 20000)]);
    money.matchPolicyConfigured = true;
    await tapLine(tester);
    await tap(tester, key('bank-match-invoice-id-A'));
    await tap(tester, confirm);
    expect(key('bank-review'), findsNothing);
    expect(find.text('A, €150.00: awaiting approval'), findsOneWidget);
    expect((await line()).status, BankLineStatus.pending);
  });

  testWidgets('when nothing was sent the review says so and offers to try again', (tester) async {
    await open(tester, [_invoice('A', 20000)]);
    bank.declines = true;
    await tapLine(tester);
    await tap(tester, key('bank-match-invoice-id-A'));
    await tap(tester, confirm);
    expect(find.textContaining('Not saved: '), findsOneWidget);
    expect(find.textContaining('still due', findRichText: true), findsOneWidget, reason: 'only the equation, no success');
    expect(find.text('Try again'), findsOneWidget);
    bank.declines = false;
    await tap(tester, confirm);
    expect(find.text('Paid on A, €50.00 still due'), findsOneWidget);
  });

  for (final waits in [false, true]) {
    testWidgets('a server that lists no parts: Check again finds the one invoice${waits ? ', awaiting approval' : ''}', (tester) async {
      await open(tester, [_invoice('A', 15000)]);
      bank
        ..older = true
        ..silence = Completer<void>();
      money.matchPolicyConfigured = waits;
      await tapLine(tester);
      await tap(tester, key('bank-match-invoice-id-A'));
      await tester.tap(confirm);
      await tester.pump(const Duration(seconds: 4));
      await tap(tester, find.text('Check again'));
      expect(key('bank-review'), findsNothing);
      expect(find.text(waits ? 'A, €150.00: awaiting approval' : 'Settles A'), findsOneWidget);
      bank.silence!.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('more than the one invoice owes is written as a separate credit', (tester) async {
    await open(tester, [_invoice('A', 10000)]);
    await tapLine(tester);
    await tap(tester, key('bank-match-invoice-id-A'));
    await tap(tester, key('bank-match-credit-note'));
    await tap(tester, confirm);
    expect(find.text('Settles A'), findsOneWidget, reason: 'nothing is said to stay as credit');
    expect((await line()).invoiceId, 'id-A');
    expect(money.invoiceMatchesStore['id-A']!.resolution, MatchResolution.overCreditNote.wire);
  });

  testWidgets('more than the one invoice owes is forced only with a note', (tester) async {
    await open(tester, [_invoice('A', 10000)]);
    await tapLine(tester);
    await tap(tester, key('bank-match-invoice-id-A'));
    await tap(tester, key('bank-match-force'));
    await tap(tester, confirm);
    expect(find.text('A note is required.'), findsOneWidget);
    expect((await line()).status, BankLineStatus.open, reason: 'nothing was sent');
    await tester.enterText(key('bank-match-note'), 'Paid twice, agreed by phone');
    await tap(tester, confirm);
    expect(find.text('Settles A'), findsOneWidget);
    final match = money.invoiceMatchesStore['id-A']!;
    expect((match.resolution, match.note), (MatchResolution.overForced.wire, 'Paid twice, agreed by phone'));
  });

  testWidgets('at the desk the invoices that add up are one row, and it opens the review with both', (tester) async {
    await open(tester, [_invoice('INV-1', 10000), _invoice('INV-2', 5000)], texts: ['INV-1 and INV-2'], panes: true);
    expect(find.descendant(of: key('bank-candidate-set'), matching: find.text('2 invoices, together exactly €150.00')), findsOneWidget);
    await tap(tester, key('bank-candidate-set'));
    expect(key('bank-review-part-id-INV-1'), findsOneWidget);
    expect(key('bank-review-part-id-INV-2'), findsOneWidget);
    expect(find.text('Confirm €150.00 for 2 invoices'), findsOneWidget);
  });

  testWidgets('an amount stands and is read as the business writes it, and says why it is none', (tester) async {
    await open(tester, [_invoice('A', 20050)], texts: ['A'], formats: 'de_DE');
    await tapLine(tester);
    await tap(tester, key('bank-match-invoice-id-A'));
    final field = key('bank-review-amount-id-A');
    expect(find.descendant(of: field, matching: find.text('150,00')), findsOneWidget);
    await tester.enterText(field, '49,50');
    await tester.pump();
    expect(find.descendant(of: confirm, matching: find.textContaining('49,50')), findsOneWidget, reason: 'what is typed is what is sent');
    await tester.enterText(field, '49,505');
    await tester.pump();
    final problem = readAmountInput('49,505', locale: 'de_DE', currency: 'EUR', allowNegative: false).problem!;
    expect(find.text(amountInputProblemText(AppLocalizationsEn(), problem, currency: 'EUR')), findsOneWidget);
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
  });

  testWidgets('a wrong amount is told at its field and cannot be sent', (tester) async {
    await open(tester, [_invoice('A', 10000)]);
    await tapLine(tester);
    await tap(tester, key('bank-match-invoice-id-A'));
    await tester.enterText(key('bank-review-amount-id-A'), '120');
    await tester.pumpAndSettle();
    expect(find.text('More than is open on the invoice.'), findsOneWidget);
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
  });

  testWidgets('a lost answer keeps the review; Try again books it once', (tester) async {
    await open(tester, [_invoice('A', 20000)]);
    bank.losses = 1;
    await tapLine(tester);
    await tap(tester, key('bank-match-invoice-id-A'));
    await tap(tester, confirm);
    expect(find.textContaining('Not saved: '), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    await tap(tester, confirm);
    expect(key('bank-review'), findsNothing);
    expect(bank.requests, hasLength(2));
    expect(bank.requests.toSet(), hasLength(1));
    expect((await line()).allocations.single.amountCents, 15000);
  });

  testWidgets('no answer for a while offers a check, which finds what was booked', (tester) async {
    await open(tester, [_invoice('A', 20000)]);
    bank.silence = Completer<void>();
    await tapLine(tester);
    await tap(tester, key('bank-match-invoice-id-A'));
    await tester.tap(confirm);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('No answer yet.'), findsOneWidget);
    await tap(tester, find.text('Check again'));
    expect(key('bank-review'), findsNothing);
    expect(find.text('Paid on A, €50.00 still due'), findsOneWidget);
    bank.silence!.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a check that gets no answer either is offered again', (tester) async {
    await open(tester, [_invoice('A', 20000)]);
    bank.silence = Completer<void>();
    await tapLine(tester);
    await tap(tester, key('bank-match-invoice-id-A'));
    await tester.tap(confirm);
    await tester.pump(const Duration(seconds: 4));
    final quiet = bank.quietReads = Completer<void>();
    await tester.tap(find.text('Check again'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    expect(find.text('No answer yet.'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('No answer yet.'), findsOneWidget);
    bank.quietReads = null;
    await tap(tester, find.text('Check again'));
    expect(find.text('Paid on A, €50.00 still due'), findsOneWidget);
    quiet.complete();
    bank.silence!.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('an amount that changed asks for a new review with the figures of now', (tester) async {
    final seen = [_invoice('A', 20000)];
    await open(tester, seen);
    await tapLine(tester);
    await tap(tester, key('bank-match-invoice-id-A'));
    // Someone changes what the invoice owes while the review is open.
    seen[0] = money.invoices[money.invoices.indexWhere((i) => i.id == 'id-A')] = _invoice('A', 16000);
    await tap(tester, confirm);
    expect(find.textContaining('has changed'), findsOneWidget);
    expect((await line()).allocations, isEmpty);
    await tap(tester, find.text('Review again'));
    expect(find.text('€160.00 open, €150.00 applied, €10.00 still due'), findsOneWidget);
    await tap(tester, confirm);
    expect((await line()).allocations.single.amountCents, 15000);
  });

  testWidgets('leaving the review keeps the row and the place in the list', (tester) async {
    await open(tester, forty, texts: [for (var i = 0; i < 30; i++) 'text $i'], size: const Size(1440, 900), panes: true);
    final row = key('bank-line-tile-${(await line(25)).id}');
    final rows = find.descendant(of: find.byType(ListView).first, matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(row, 300, scrollable: rows);
    await tester.pump(); // the row stands in its place only once the scrolled frame is drawn
    await tap(tester, row);
    final before = tester.getTopLeft(row);
    await tap(tester, key('bank-candidate-id-N10'));
    await tap(tester, key('bank-match-cancel'));
    expect(key('bank-review'), findsNothing);
    expect(tester.getTopLeft(row), before);
    expect(tester.widget<ListTile>(row).selected, isTrue);
  });
}
