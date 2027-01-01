// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4645 -- the chart of accounts as a page: accounts as a table, an account as a task (added and edited as two titled
// tasks, problems under their fields, a refused save keeping what was typed and saying why, a save said, an unused
// account removed), the suggested chart read before it is taken and finished when it stopped half-way, the entry kinds
// as a table with the required ones marked and rate groups in words, a dated change with its history, and the read's
// failure with Try again.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/book_period_repository.dart';
import 'package:deskilo/core/demo/data/book_profile_repository.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/application/generic_journal_export.dart';
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo/features/money/domain/cash_reason.dart';
import 'package:deskilo/features/money/providers/book_period_providers.dart';
import 'package:deskilo/features/money/providers/book_profile_providers.dart';
import 'package:deskilo/features/money/providers/books_page_providers.dart' show bookYearCheckProvider;
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/workspace/domain/site.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show BookPeriodsOverview;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

final _en = AppLocalizationsEn();

/// The books of the test: a read that can fail, and a mapping save that can be refused as stale.
class _Books extends FakeBookProfileRepository {
  bool failRead = false;
  bool staleMapping = false;

  @override
  Future<({List<BookAccount> accounts, List<BookMapping> mappings})> fetchBookChart(String workspaceId) {
    if (failRead) throw Exception('offline');
    return super.fetchBookChart(workspaceId);
  }

  @override
  Future<BookMapping?> saveBookMapping({
    required String workspaceId,
    required String issuerSiteId,
    required BookRole role,
    required String accountId,
    required DateTime effectiveFrom,
    required int expectedRevision,
    String? qualifier,
  }) async {
    if (staleMapping) return null;
    return super.saveBookMapping(
      workspaceId: workspaceId,
      issuerSiteId: issuerSiteId,
      role: role,
      accountId: accountId,
      effectiveFrom: effectiveFrom,
      expectedRevision: expectedRevision,
      qualifier: qualifier,
    );
  }
}

/// Periods are off in this test's business, and the server then refuses to list them.
class _PeriodsOff extends FakeBookPeriodRepository {
  _PeriodsOff() : super(today: DateTime(2026, 12, 22));

  @override
  Future<BookPeriodsOverview> fetch(String workspaceId) async =>
      throw StateError('accounting periods are switched off in this space');
}

BookAccount _account(String ws, String code, String name, AccountType type, {AccountOrigin origin = AccountOrigin.manual}) =>
    BookAccount(
      id: 'acc-$code',
      workspaceId: ws,
      issuerSiteId: 's1',
      code: code,
      name: name,
      type: type,
      isPosting: true,
      origin: origin,
      revision: 1,
    );

Finder _key(String k) => find.byKey(ValueKey(k));

Future<({_Books books, String ws})> _pump(
  WidgetTester tester, {
  Size size = const Size(1440, 1000),
  void Function(_Books books, String ws)? seed,
  String path = '${Routes.bookChart}?step=accounts',
  bool site = true,
  FutureOr<List<CashReason>> Function()? reasons,
  GenericJournal? check,
}) async {
  final workspace = FakeWorkspaceRepository.withWorkspace(
    featureFlags: const {'moneyTab': true, 'invoicing': true, 'accountingBook': true},
  );
  final ws = workspace.workspaces.first.id;
  workspace.sites.removeWhere((_) => !site);
  workspace.sites.addAll([
    if (site)
    Site(id: 's1', workspaceId: ws, name: 'Atelier', legalId: '111', countryCode: 'FR', isDefault: true),
  ]);
  final books = _Books();
  seed?.call(books, ws);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: workspace),
        bookProfileRepositoryProvider.overrideWithValue(books),
        bookPeriodRepositoryProvider.overrideWithValue(_PeriodsOff()),
        if (check != null) bookYearCheckProvider.overrideWith((ref, _) async => check),
        if (reasons != null) cashReasonsProvider.overrideWith((ref, _) => reasons()),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(path));
  await tester.pumpAndSettle();
  return (books: books, ws: ws);
}

/// The accounts every book needs, for the three kinds of entry it cannot do without.
void _required(_Books books, String ws) {
  for (final (role, code, type) in [
    (BookRole.customers, '411000', AccountType.asset),
    (BookRole.revenue, '706000', AccountType.income),
    (BookRole.bank, '512000', AccountType.asset),
  ]) {
    books.accounts.add(_account(ws, code, role.name, type));
    books.mappings.add(
      BookMapping(
        id: 'map-$code', workspaceId: ws, issuerSiteId: 's1', role: role, accountId: 'acc-$code',
        effectiveFrom: DateTime(2020), revision: 1,
      ),
    );
  }
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  // scrolled into view only when it is not: ensureVisible also slides the tab view under it
  if (f.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
  }
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an empty chart offers the suggested one, read before it is taken; taken, the accounts are a table', (
    tester,
  ) async {
    final (:books, ws: _) = await _pump(tester);
    expect(find.text(_en.bookChartPageTitle), findsWidgets);
    expect(_key('book-chart-empty'), findsOneWidget);
    await _tap(tester, _key('book-chart-suggest'));
    // read first: nothing is saved until the person asks
    expect(books.accounts, isEmpty);
    expect(find.textContaining('These accounts will be added'), findsOneWidget);
    await _tap(tester, _key('book-chart-suggest-add'));
    expect(books.accounts, isNotEmpty);
    expect(find.text(_en.bookChartSuggestedDone), findsOneWidget);
    expect(_key('book-account-${books.accounts.first.code}'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a suggested chart that stopped half-way is finished: only what is missing is saved', (tester) async {
    final (:books, :ws) = await _pump(
      tester,
      seed: (books, ws) => books.accounts.add(
        _account(ws, '411', 'Clients', AccountType.asset, origin: AccountOrigin.suggested),
      ),
    );
    expect(_key('book-chart-finish'), findsOneWidget);
    await _tap(tester, _key('book-chart-suggest'));
    await _tap(tester, _key('book-chart-suggest-add'));
    expect(books.accounts.where((a) => a.code == '411'), hasLength(1), reason: 'the account already there is kept, not added twice');
    expect(books.accounts.length, greaterThan(1));
    expect(_key('book-chart-finish'), findsNothing);
  });

  testWidgets('adding and editing are two titled tasks; a problem shows under its field and a save is said', (
    tester,
  ) async {
    final (:books, :ws) = await _pump(
      tester,
      seed: (books, ws) => books.accounts.add(_account(ws, '512', 'Banque', AccountType.asset)),
    );
    await _tap(tester, _key('book-account-add'));
    expect(find.text(_en.bookAccountAdd), findsWidgets);
    expect(find.text(_en.bookAccountType), findsWidgets, reason: 'the type menu is labelled');
    await tester.enterText(_key('book-account-code'), '41 1');
    await _tap(tester, _key('book-account-save'));
    expect(find.text(_en.bookAccountCodeInvalid), findsOneWidget);
    expect(find.text(_en.bookAccountNameRequired), findsOneWidget);
    await tester.enterText(_key('book-account-code'), '411');
    await tester.enterText(_key('book-account-name'), 'Clients');
    await _tap(tester, _key('book-account-save'));
    expect(find.text(_en.bookAccountSaved), findsOneWidget);
    expect(books.accounts.map((a) => a.code), containsAll(['411', '512']));

    // editing is its own task, titled with the account, and does not add one
    await _tap(tester, _key('book-account-512'));
    expect(find.text(_en.bookAccountEditTitle('512')), findsOneWidget);
    expect(_key('form-sheet-cancel'), findsOneWidget);
    await _tap(tester, _key('form-sheet-cancel'));
    expect(books.accounts, hasLength(2));
  });

  testWidgets('a code another account has is said as such, and what was typed stays', (tester) async {
    await _pump(tester, seed: (books, ws) => books.accounts.add(_account(ws, '512', 'Banque', AccountType.asset)));
    await _tap(tester, _key('book-account-add'));
    await tester.enterText(_key('book-account-code'), '512');
    await tester.enterText(_key('book-account-name'), 'Second bank');
    await _tap(tester, _key('book-account-save'));
    expect(find.text(_en.bookAccountCodeTaken), findsOneWidget);
    expect(find.text(_en.bookSaveFailed), findsNothing, reason: 'never the connection sentence');
    expect(find.text('Second bank'), findsOneWidget, reason: 'the typed name is kept');
  });

  testWidgets('an account an entry kind uses keeps its code, type and postings, says why, and cannot be removed; '
      'an unused one is removed after a question', (tester) async {
    final (:books, :ws) = await _pump(
      tester,
      seed: (books, ws) {
        books.accounts
          ..add(_account(ws, '512', 'Banque', AccountType.asset))
          ..add(_account(ws, '580', 'Virements', AccountType.asset));
        books.mappings.add(
          BookMapping(
            id: 'm1',
            workspaceId: ws,
            issuerSiteId: 's1',
            role: BookRole.bank,
            accountId: 'acc-512',
            effectiveFrom: DateTime.utc(2026),
            revision: 1,
          ),
        );
      },
    );
    expect(find.descendant(of: _key('book-account-used-512'), matching: find.text(_en.bookRoleBank), matchRoot: true), findsOneWidget);
    await _tap(tester, _key('book-account-512'));
    expect(_key('book-account-locked'), findsOneWidget);
    expect(tester.widget<TextField>(find.descendant(of: _key('book-account-code'), matching: find.byType(TextField))).enabled, isFalse);
    expect(_key('book-account-remove'), findsNothing);
    await _tap(tester, _key('form-sheet-cancel'));

    await _tap(tester, _key('book-account-580'));
    await _tap(tester, _key('book-account-remove'));
    await _tap(tester, _key('book-account-remove-confirm'));
    expect(find.text(_en.bookAccountRemoved), findsOneWidget);
    expect(books.accounts.map((a) => a.code), ['512']);
  });

  testWidgets('the entry kinds are a table: the required marked, a change dated, the earlier versions on request', (
    tester,
  ) async {
    final (:books, :ws) = await _pump(
      tester,
      seed: (books, ws) {
        books.accounts
          ..add(_account(ws, '512', 'Banque', AccountType.asset))
          ..add(_account(ws, '5121', 'Banque 2', AccountType.asset))
          ..add(_account(ws, '7061', 'Ventes taux réduit', AccountType.income));
        books.mappings.add(
          BookMapping(
            id: 'm0',
            workspaceId: ws,
            issuerSiteId: 's1',
            role: BookRole.revenue,
            qualifier: 'reduced',
            accountId: 'acc-7061',
            effectiveFrom: DateTime.utc(2026),
            revision: 1,
          ),
        );
        books.mappings.add(
          BookMapping(
            id: 'm1',
            workspaceId: ws,
            issuerSiteId: 's1',
            role: BookRole.bank,
            accountId: 'acc-512',
            effectiveFrom: DateTime.utc(2026),
            revision: 1,
          ),
        );
      },
    );
    await _tap(tester, _key('book-chart-tab-entries'));
    for (final role in [BookRole.customers, BookRole.revenue, BookRole.bank]) {
      expect(_key('book-role-required-${role.wire}'), findsOneWidget);
    }
    expect(_key('book-role-required-${BookRole.fees.wire}'), findsNothing);
    expect(
      find.text('${_en.bookRoleRevenue} · ${_en.vatGroupReduced}'),
      findsOneWidget,
      reason: 'a rate group is named in words, under its kind',
    );

    await _tap(tester, _key('book-role-${BookRole.bank.wire}'));
    expect(find.text(_en.bookMappingChangeTitle(_en.bookRoleBank)), findsOneWidget);
    expect(_key('book-mapping-history'), findsOneWidget);
    await _tap(tester, _key('book-mapping-account-5121'));
    await tester.enterText(find.descendant(of: _key('book-mapping-from'), matching: find.byType(TextField)), '06/01/2026'); // the English reader's month first
    await _tap(tester, _key('book-mapping-save'));
    final latest = bookMappingHistory(books.mappings, 's1', BookRole.bank).first;
    expect(latest.accountId, 'acc-5121');
    expect(latest.effectiveFrom, DateTime.utc(2026, 6), reason: 'the day the person chose, not today');
    expect(books.mappings.where((m) => m.role == BookRole.bank), hasLength(2), reason: 'the version before is kept');
  });

  testWidgets("the owner's money can have an account for each way, and the first one holds from the start of the books", (tester) async {
    final (:books, ws: _) = await _pump(
      tester,
      size: const Size(1440, 2600),
      seed: (books, ws) => books.accounts
        ..add(_account(ws, '108', 'Compte de l’exploitant', AccountType.equity))
        ..add(_account(ws, '109', 'Retraits', AccountType.equity)),
    );
    await _tap(tester, _key('book-chart-tab-entries'));
    Future<BookMapping> chosen(String wire, String code) async {
      await _tap(tester, _key('book-role-$wire'));
      await _tap(tester, _key('book-mapping-account-$code'));
      await _tap(tester, _key('book-mapping-save'));
      return books.mappings.last;
    }

    final first = await chosen('own_money', '108');
    expect((first.effectiveFrom.month, first.effectiveFrom.day), (1, 1), reason: 'the movements it is asked for are older than today');
    final out = await chosen('own_money:out', '109');
    expect((out.role, out.qualifier, out.accountId), (BookRole.ownMoney, 'out', 'acc-109'));
    expect(out.effectiveFrom.isAfter(first.effectiveFrom), isTrue, reason: 'what the books hold already keeps its account');
    expect(_key('book-role-own_money:in'), findsOneWidget);
  });

  testWidgets('the charges of the bank can have an account, beside what the payment providers keep', (tester) async {
    final (:books, ws: _) = await _pump(
      tester,
      size: const Size(1440, 2600),
      seed: (books, ws) => books.accounts.add(_account(ws, '627000', 'Services bancaires', AccountType.expense)),
    );
    await _tap(tester, _key('book-chart-tab-entries'));
    expect(find.text('Bank charges'), findsOneWidget, reason: 'the words of the bank statement');
    await _tap(tester, _key('book-role-fees:bank'));
    await _tap(tester, _key('book-mapping-account-627000'));
    await _tap(tester, _key('book-mapping-save'));
    final made = books.mappings.last;
    expect((made.role, made.qualifier, made.accountId), (BookRole.fees, 'bank', 'acc-627000'));
  });

  testWidgets('an entry of the year without an account keeps the accounts open, and its kind stands first and marked', (tester) async {
    await _pump(tester, seed: _required, check: const JournalBlocked(['own_money']));
    expect(_key('books-step-accounts-open'), findsOneWidget, reason: 'the accounts are not ready while a file waits for one');
    expect(_key('book-role-open-own_money'), findsOneWidget, reason: 'the page opens where the account is chosen');
    final top = tester.getTopLeft(_key('book-role-account-own_money')).dy;
    expect(top, lessThan(tester.getTopLeft(_key('book-role-account-customers')).dy));
  });

  testWidgets('with an account for every entry of the year the accounts are ready', (tester) async {
    await _pump(tester, seed: _required, check: const JournalBlocked([], documents: ['INV-1']));
    expect(_key('books-step-accounts-done'), findsOneWidget);
    expect(_key('book-account-411000'), findsOneWidget, reason: 'the page opens at the accounts');
  });

  testWidgets('a refused change says why, and the table keeps what the books hold', (tester) async {
    final (:books, :ws) = await _pump(
      tester,
      seed: (books, ws) {
        books.accounts
          ..add(_account(ws, '512', 'Banque', AccountType.asset))
          ..add(_account(ws, '5121', 'Banque 2', AccountType.asset));
        books.staleMapping = true;
      },
    );
    await _tap(tester, _key('book-chart-tab-entries'));
    await _tap(tester, _key('book-role-${BookRole.bank.wire}'));
    await _tap(tester, _key('book-mapping-account-5121'));
    await _tap(tester, _key('book-mapping-save'));
    expect(find.text(_en.bookStale), findsOneWidget);
    await _tap(tester, _key('form-sheet-cancel'));
    expect(
      find.descendant(of: _key('book-role-account-${BookRole.bank.wire}'), matching: find.text(_en.bookMappingNone), matchRoot: true),
      findsOneWidget,
    );
    expect(books.mappings, isEmpty);
  });

  testWidgets("a cash reason of the business's own is called by its name, and by its code only while nobody can read it", (tester) async {
    void seed(_Books books, String ws) {
      books.accounts.add(_account(ws, '6257', 'Réceptions', AccountType.expense));
      books.mappings.add(
        BookMapping(
          id: 'm1',
          workspaceId: ws,
          issuerSiteId: 's1',
          role: BookRole.cashReason,
          qualifier: 'own_7f3a',
          accountId: 'acc-6257',
          effectiveFrom: DateTime(2026),
          revision: 1,
        ),
      );
    }

    await _pump(
      tester,
      size: const Size(1440, 3000),
      seed: seed,
      reasons: () => const [CashReason(code: 'own_7f3a', builtin: false, name: 'Flowers', processes: {CashReasonProcess.paidOut})],
    );
    expect(find.textContaining('own_7f3a'), findsNothing);
    expect(find.textContaining('Flowers'), findsWidgets, reason: 'beside the account it uses');
    await _tap(tester, _key('book-chart-tab-entries'));
    expect(find.textContaining('own_7f3a'), findsNothing);
    await _tap(tester, _key('book-role-cash_reason:own_7f3a'));
    expect(find.textContaining('Flowers'), findsWidgets, reason: 'in the title of the change');
  });

  testWidgets('a read that fails says so with Try again, and the chart comes back', (tester) async {
    final (:books, ws: _) = await _pump(tester, seed: (books, _) => books.failRead = true);
    expect(_key('book-chart-retry'), findsOneWidget);
    books.failRead = false;
    await _tap(tester, _key('book-chart-retry'));
    expect(_key('book-chart-empty'), findsOneWidget);
  });

  testWidgets('on a phone the accounts are cards and an account opens as a sheet', (tester) async {
    await _pump(
      tester,
      size: const Size(390, 844),
      seed: (books, ws) => books.accounts.add(_account(ws, '512', 'Banque', AccountType.asset)),
    );
    await _tap(tester, _key('book-account-512'));
    expect(find.text(_en.bookAccountEditTitle('512')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('the page opens at the question and answers it in one tap at ${width.toInt()} px', (tester) async {
      final t = await _pump(tester, size: Size(width, 900), path: Routes.bookChart);
      expect(_key('books-step-keeper-open'), findsOneWidget);
      expect(_key('books-keeper-me').hitTestable(), findsOneWidget);
      // one column on a phone, two from a tablet on
      final step = tester.getRect(_key('books-step-keeper'));
      final question = tester.getRect(find.text(_en.booksQuestion));
      expect(question.left >= step.right, width >= 768, reason: 'steps $step, question $question');
      expect(step.overlaps(question), isFalse);
      await _tap(tester, _key('books-keeper-me'));
      expect(_key('books-step-keeper-done'), findsOneWidget);
      expect(_key('books-step-accounts-done'), findsOneWidget);
      expect(t.books.mappings, isNotEmpty);
      final starts = {for (final m in t.books.mappings) (m.effectiveFrom.month, m.effectiveFrom.day)};
      expect(starts, {(1, 1)});
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('without any address the page says so instead of staying blank', (tester) async {
    await _pump(tester, path: Routes.bookChart, site: false);
    expect(_key('books-no-site'), findsOneWidget);
  });
}
