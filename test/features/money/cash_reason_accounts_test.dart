// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The account of a cash reason, set in the reason's sheet: money in transit until one is chosen, any type but revenue, a
// field for each issuer that keeps books, and from a day after the closed periods.
import 'package:deskilo/app/realtime_invalidations.dart' show invalidationFor;
import 'package:deskilo/core/demo/data/book_profile_repository.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart' show invalidationLookupProvider;
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo/features/money/domain/cash_reason.dart';
import 'package:deskilo/features/money/domain/cash_reason_accounts.dart';
import 'package:deskilo/features/money/presentation/till_drawer/cash_reason_account_fields.dart';
import 'package:deskilo/features/money/presentation/till_drawer/cash_reasons_screen.dart';
import 'package:deskilo/features/money/providers/book_profile_providers.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

BookAccount _account(String site, String code, AccountType type) => BookAccount(
  id: '$site-$code', workspaceId: 'ws-1', issuerSiteId: site, code: code, name: 'Account $code',
  type: type, isPosting: true, origin: AccountOrigin.manual, revision: 1,
);

BookMapping _mapping(String site, BookRole role, String code, {String? qualifier}) => BookMapping(
  id: '$site-${role.wire}-$qualifier', workspaceId: 'ws-1', issuerSiteId: site, role: role, qualifier: qualifier,
  accountId: '$site-$code', effectiveFrom: DateTime(2020), revision: 1,
);

/// The books of [sites], each with money in transit, equity, a cost and revenue.
FakeBookProfileRepository _books(List<String> sites, {bool closed = false}) {
  final books = closed ? _ClosedBooks() : FakeBookProfileRepository();
  for (final s in sites) {
    books.accounts.addAll([
      _account(s, '1360', AccountType.asset), _account(s, '1800', AccountType.equity),
      _account(s, '4900', AccountType.expense), _account(s, '8400', AccountType.income),
    ]);
    books.mappings.addAll([_mapping(s, BookRole.clearing, '1360'), _mapping(s, BookRole.expenses, '4900')]);
  }
  return books;
}

/// Books whose periods are closed up to today: the server refuses the day.
class _ClosedBooks extends FakeBookProfileRepository {
  @override
  Future<BookMapping?> saveBookMapping({
    required String workspaceId, required String issuerSiteId, required BookRole role, required String accountId,
    required DateTime effectiveFrom, required int expectedRevision, String? qualifier,
  }) => throw const BookChartRefused(BookChartRefusal.periodClosed);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await _settle(tester);
}

Future<DemoTillDrawer> _open(WidgetTester tester, Size size, FakeBookProfileRepository books, List<String> sites, {bool sets = true}) async {
  final drawer = DemoTillDrawer();
  await pumpApp(tester, const CashReasonsScreen(workspaceId: 'ws-1'), size: size, overrides: [
    // the reads a save repeats are named by the app's own list
    invalidationLookupProvider.overrideWithValue(invalidationFor),
    tillDrawerPortProvider.overrideWithValue(drawer),
    bookProfileRepositoryProvider.overrideWithValue(books),
    cashReasonAccountsEditableProvider.overrideWithValue(sets),
    bookChartProvider.overrideWith((ref) async => (accounts: [...books.accounts], mappings: [...books.mappings])),
    cashReasonIssuersProvider.overrideWithValue(
      () async => (issuers: [for (final s in sites) (id: s, name: 'Site $s')], today: DateTime(2027, 3, 15)),
    ),
  ]);
  await _settle(tester);
  return drawer;
}

Finder _field(String site) => find.byKey(ValueKey('cash-reason-account-$site'));

Future<void> _choose(WidgetTester tester, String site, String words) async {
  await _tap(tester, _field(site));
  await _tap(tester, find.text(words).last);
}

void main() {
  test('the choices leave out revenue and name the account that holds', () {
    final books = _books(['s1']);
    books.mappings.add(_mapping('s1', BookRole.cashReason, '1800', qualifier: 'withdrawal'));
    CashReasonAccountChoice of(String? code) => cashReasonAccountChoices(
      code: code, issuers: [(id: 's1', name: 'One'), (id: 's2', name: 'No chart')],
      accounts: books.accounts, mappings: books.mappings, today: DateTime(2027),
    ).single;
    expect([for (final a in of('withdrawal').accounts) a.code], ['1800', '4900']);
    expect(of('withdrawal').current?.code, '1800');
    expect(of('change').current, isNull);
    expect(of(null).fallback?.code, '1360');
    expect(of('expense').fallback?.code, '4900', reason: 'an expense is a cost while it has no account of its own');
  });

  test('a reason that names the account of the money in transit has none of its own', () {
    final books = _books(['s1']);
    books.mappings.add(_mapping('s1', BookRole.cashReason, '1360', qualifier: 'other'));
    expect(
      cashReasonAccountChoices(code: 'other', issuers: [(id: 's1', name: 'One')], accounts: books.accounts,
        mappings: books.mappings, today: DateTime(2027)).single.current,
      isNull,
    );
  });

  for (final (label, size) in const [('phone', Size(390, 844)), ('desk', Size(1440, 900))]) {
    group('at a $label', () {
      testWidgets('a reason gets an account of its own, and goes back to money in transit', (tester) async {
        final books = _books(['s1']);
        await _open(tester, size, books, ['s1']);
        await _tap(tester, find.byKey(const ValueKey('cash-reason-other')));
        expect(find.text(_en.cashReasonsAccountDefault), findsOneWidget);
        expect(find.byType(CashReasonAccountFields), findsOneWidget);
        expect(find.text(_en.cashReasonsAccountHelp), findsOneWidget);
        expect(find.byKey(const ValueKey('cash-reason-account-from')), findsNothing, reason: 'nothing changed: no day is asked');
        await _choose(tester, 's1', '1800 · Account 1800');
        expect(find.byKey(const ValueKey('cash-reason-account-from')), findsOneWidget);
        await _tap(tester, find.byKey(const ValueKey('cash-reason-save')));
        BookMapping saved() => books.mappings.lastWhere((m) => m.role == BookRole.cashReason);
        expect((saved().qualifier, saved().accountId), ('other', 's1-1800'));
        expect(find.byKey(const ValueKey('cash-reason-save')), findsNothing);

        await _tap(tester, find.byKey(const ValueKey('cash-reason-other')));
        expect(find.text('1800 · Account 1800'), findsOneWidget);
        await _choose(tester, 's1', _en.cashReasonsAccountDefault);
        await _tap(tester, find.byKey(const ValueKey('cash-reason-save')));
        expect(saved().accountId, 's1-1360');
        expect(tester.takeException(), isNull);
      });

      testWidgets('two issuers are asked each, by their names', (tester) async {
        final books = _books(['s1', 's2']);
        await _open(tester, size, books, ['s1', 's2']);
        await _tap(tester, find.byKey(const ValueKey('cash-reason-change')));
        expect(find.text(_en.cashReasonsAccountOf('Site s1')), findsOneWidget);
        expect(find.text(_en.cashReasonsAccountOf('Site s2')), findsOneWidget);
        await _choose(tester, 's2', '1800 · Account 1800');
        await _tap(tester, find.byKey(const ValueKey('cash-reason-save')));
        expect([for (final m in books.mappings) if (m.role == BookRole.cashReason) m.accountId], ['s2-1800']);
      });
    });
  }

  testWidgets('a day in a closed period is refused in words, and a new reason is not added twice', (tester) async {
    final drawer = await _open(tester, const Size(390, 844), _books(['s1'], closed: true), ['s1']);
    await _tap(tester, find.byKey(const ValueKey('cash-reason-add')));
    await tester.enterText(find.byKey(const ValueKey('cash-reason-name')), 'Withdrawal');
    await _tap(tester, find.byKey(const ValueKey('cash-reason-use-paid_out')));
    await _choose(tester, 's1', '1800 · Account 1800');
    await _tap(tester, find.byKey(const ValueKey('cash-reason-save')));
    expect(find.text(_en.cashReasonsAccountClosed), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('cash-reason-save')));
    final reasons = await drawer.cashReasons('ws-1');
    expect([for (final r in reasons) if (r.name == 'Withdrawal') r.code], hasLength(1));
  });

  testWidgets('who sets no accounts, and a reason that moves no cash, is not asked', (tester) async {
    await _open(tester, const Size(390, 844), _books(['s1']), ['s1'], sets: false);
    await _tap(tester, find.byKey(const ValueKey('cash-reason-other')));
    expect(find.byType(AppDropdownField<String>), findsNothing);
    expect(cashReasonMovesCash({CashReasonProcess.countDifference, CashReasonProcess.priceOverride}), isFalse);
  });
}
