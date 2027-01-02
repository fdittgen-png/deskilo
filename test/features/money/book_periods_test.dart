// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2365 -- closing a period of the books: what the commands refuse before
// sending, the rules the demo twin keeps in step with the server (pgTAP 234),
// and the sheet from the list to the dialogs. A reopening states why; an
// owner-only door is not offered to anyone else.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/book_period_repository.dart';
import 'package:deskilo/core/demo/seed/demo_book_period_seed.dart';
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/features/money/application/book_period_commands.dart';
import 'package:deskilo/features/money/domain/book_period_days.dart';
import 'package:deskilo/features/money/presentation/money_refusal_words.dart';
import 'package:deskilo/features/money/presentation/widgets/book_periods_sheet.dart';
import 'package:deskilo/features/money/providers/book_period_providers.dart';
import 'package:deskilo/features/money/providers/business_day_provider.dart';
import 'package:deskilo/features/money/providers/closing_warnings_provider.dart';
import 'package:deskilo/features/money/providers/invoicing_overview_providers.dart' show ToInvoiceEntry, monthToInvoiceProvider;
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show InvoiceKind;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// [body] on a page of its own, on the day of this test.
Widget _app(Widget body, List<Override> overrides, {Locale? locale}) => ProviderScope(
  key: UniqueKey(),
  overrides: _onTheDay(overrides),
  child: MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: SingleChildScrollView(child: body)),
  ),
);

final _today = DateTime(2026, 10, 18);

/// [more] on the day of this test.
List<Override> _onTheDay(List<Override> more) => [businessDayProvider.overrideWithValue(_today), ...more];

/// A period closed by the owner, from [from] to [to].
BookPeriod _closed(DateTime from, DateTime to, {DateTime? reopenedAt}) =>
    BookPeriod(id: 'p-${from.month}', from: from, to: to, reason: BookPeriodReason.owner, reopenedAt: reopenedAt);

/// A refusal of the server for the closing of a period, with its detail.
Matcher _refusal(String detail) => throwsA(isA<PostgrestException>()
    .having((e) => e.code, 'code', DkCode.dkb09)
    .having((e) => e.details, 'details', contains(detail)));

/// Shows the periods of [repo], to the owner unless told otherwise.
Future<void> _show(WidgetTester tester, FakeBookPeriodRepository repo, {bool isOwner = true, Locale? locale}) async {
  await tester.pumpWidget(_app(
    BookPeriodsView(workspaceId: 'ws', isOwner: isOwner),
    [bookPeriodRepositoryProvider.overrideWithValue(repo)],
    locale: locale,
  ));
  await tester.pumpAndSettle();
}

/// Scrolls to what is keyed [key], taps it and waits until what it opens stands.
Future<void> _tap(WidgetTester tester, String key) async {
  await Scrollable.ensureVisible(tester.element(find.byKey(ValueKey(key))));
  await tester.pump();
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

/// Opens the sheet of an owner on [repo] and taps "Close a period".
Future<void> _openClosing(WidgetTester tester, FakeBookPeriodRepository repo) async {
  await _show(tester, repo);
  await _tap(tester, 'book-period-close');
}

/// The calendar opened by the button keyed [key].
Future<CalendarDatePicker> _calendar(WidgetTester tester, String key) async {
  await _tap(tester, key);
  return tester.widget<CalendarDatePicker>(find.byType(CalendarDatePicker));
}

/// Takes the day the open calendar stands on.
Future<void> _takeDay(WidgetTester tester) async {
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

/// The periods for a file that is being made, for a business with the functions [on], answered by [repo].
Future<BookPeriodsOverview> _forAFile(BookPeriodRepository repo, Set<String>? on) {
  final container = ProviderContainer(retry: (_, _) => null, overrides: [
    bookPeriodRepositoryProvider.overrideWithValue(repo),
    enabledFeatureKeysProvider.overrideWithValue(on),
  ]);
  addTearDown(container.dispose);
  return container.listen(exportPeriodsProvider('ws').future, (_, _) {}).read();
}

/// A server that refuses every question, and counts them.
class _Refusing implements BookPeriodRepository {
  int asked = 0;

  @override
  Future<BookPeriodsOverview> fetch(String workspaceId) async {
    asked++;
    throw const PostgrestException(message: 'accounting periods are switched off in this space');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => fail('asked for ${invocation.memberName}');
}

void main() {
  test('a file is made without the periods where the function is off or they cannot be read, and with them otherwise', () async {
    final refusing = _Refusing();
    expect((await _forAFile(refusing, const {})).periods, isEmpty);
    expect(refusing.asked, 0, reason: 'the server refuses to list them then');
    expect((await _forAFile(refusing, const {accountingPeriodsKey})).periods, isEmpty, reason: 'the year counts as open');
    expect(refusing.asked, greaterThan(0));
    final kept = FakeBookPeriodRepository(today: _today, periods: [_closed(DateTime(2026), DateTime(2026, 1, 31))]);
    expect((await _forAFile(kept, const {accountingPeriodsKey})).periods, hasLength(1));
  });

  test('nothing is sent for a backwards period, a period that has not ended, or a reopening without a reason', () async {
    final repo = FakeBookPeriodRepository(today: _today);
    final commands = BookPeriodCommands(repo);
    expect(await commands.close('ws', DateTime(2025, 12, 31), DateTime(2025), _today), isNull);
    expect(await commands.close('ws', DateTime(2026), DateTime(2026, 12, 31), _today), isNull);
    expect((await repo.fetch('ws')).periods, isEmpty);
    final closed = (await commands.close('ws', DateTime(2025), DateTime(2025, 12, 31), _today))!;
    expect(closed.closed, isTrue);
    expect(await commands.reopen('ws', closed, '  '), isNull);
    expect((await repo.fetch('ws')).periods.single.closed, isTrue);
    final reopened = (await commands.reopen('ws', closed, 'The accountant found an error'))!;
    expect(reopened.closed, isFalse);
    expect(reopened.reopenReason, 'The accountant found an error');
  });

  test('a closed day is found, a reopened period holds nothing, an overlap is refused', () async {
    final repo = seedDemoBookPeriods(_today);
    final overview = await repo.fetch('ws');
    expect(overview.closedOn(DateTime(2025, 6, 15)), isNotNull);
    expect(overview.closedOn(DateTime(2026, 1, 10)), isNull);
    await expectLater(
      repo.close('ws', DateTime(2025, 6), DateTime(2025, 6, 30)),
      _refusal('overlap'),
    );
    final p = overview.periods.single;
    await repo.reopen('ws', p.id, 'again');
    expect((await repo.fetch('ws')).closedOn(DateTime(2025, 6, 15)), isNull);
  });

  test('an export of a closed year is logged as of a closed period with its digest; one reaching the open year is not', () async {
    final repo = seedDemoBookPeriods(_today);
    final commands = BookPeriodCommands(repo);
    await commands.logExport('ws', formatId: 'fec', year: 2025, content: 'a\nb\n', documents: 1);
    await commands.logExport('ws', formatId: 'fec', year: 2026, content: 'a\nb\n', documents: 1);
    final exports = (await repo.fetch('ws')).exports;
    expect(exports.map((e) => e.closedPeriod), [false, true, true]);
    expect(exports.first.sha256, exports[1].sha256, reason: 'the same bytes, the same digest');
    expect(exports.first.sha256, hasLength(64));
    expect(exports.first.rowCount, 2);
    expect(exports.first.byteCount, 4);
  });

  test('a period is over on the day after its last one: neither the command nor the Demo takes it on the last day', () async {
    final repo = FakeBookPeriodRepository(today: _today);
    final commands = BookPeriodCommands(repo);
    expect(await commands.close('ws', DateTime(2026, 10), _today, _today), isNull);
    await expectLater(repo.close('ws', DateTime(2026, 10), _today), _refusal('"from":"2026-10-19"'));
    expect(repo.periods, isEmpty);
    expect(await commands.close('ws', DateTime(2026, 10), DateTime(2026, 10, 17), _today), isNotNull);
  });

  test('the next period starts after the last closed one, without one with the month before', () {
    expect(BookPeriodDays.of(const [], _today).proposed, DateTime(2026, 9));
    expect(BookPeriodDays.of(const [], DateTime(2027)).proposed, DateTime(2026, 12));
    final days = BookPeriodDays.of([
      _closed(DateTime(2026, 6), DateTime(2026, 6, 30)),
      _closed(DateTime(2026), DateTime(2026, 5, 31)),
      _closed(DateTime(2026, 7), DateTime(2026, 7, 31), reopenedAt: _today),
    ], _today);
    expect(days.proposed, DateTime(2026, 7), reason: 'a reopened period is open');
    expect(days.last, DateTime(2026, 10, 17));
    expect(days.lastDayFor(DateTime(2026, 7)), DateTime(2026, 7, 31));
    expect(days.lastDayFor(DateTime(2026, 10)), DateTime(2026, 10, 17), reason: 'this month still runs');
    expect(days.nothingToClose, isFalse);
  });

  test('days reopened in between can be closed again when everything after them is closed up to yesterday', () {
    final september = _closed(DateTime(2026, 9), DateTime(2026, 10, 17));
    final days = BookPeriodDays.of([
      september,
      _closed(DateTime(2026, 8), DateTime(2026, 8, 31), reopenedAt: DateTime(2026, 10, 18)),
      _closed(DateTime(2026, 7), DateTime(2026, 7, 31)),
    ], _today);
    expect(days.nothingToClose, isFalse);
    expect(days.proposed, DateTime(2026, 8));
    expect(days.lastDayFor(days.proposed), DateTime(2026, 8, 31));
    expect(days.lastDayFor(DateTime(2026, 6, 20)), DateTime(2026, 6, 30));
    final short = BookPeriodDays.of([
      _closed(DateTime(2026, 8, 20), DateTime(2026, 10, 17)),
      _closed(DateTime(2026, 8), DateTime(2026, 8, 19), reopenedAt: DateTime(2026, 10, 18)),
    ], _today);
    expect(short.lastDayFor(short.proposed), DateTime(2026, 8, 19), reason: 'the next closed period starts on the 20th');
    expect(BookPeriodDays.of([september], _today).nothingToClose, isTrue, reason: 'nothing before it was ever closed');
  });

  test('a refused closing says why and from which day it works', () async {
    await initializeDateFormatting();
    registerMoneyRefusals();
    final en = AppLocalizationsEn(), de = AppLocalizationsDe();
    String? words(AppLocalizations l10n, String? details) =>
        knownRefusalText(l10n, PostgrestException(message: 'refused', code: DkCode.dkb09, details: details));
    expect(words(en, '{"from": "2026-11-01", "reason": "not_over"}'), en.refusalBookPeriodNotOver('Nov 1, 2026'));
    expect(words(de, '{"from": "2026-11-01", "reason": "not_over"}'), contains('1. Nov. 2026'));
    expect(words(en, '{"from": "2026-11-01", "what": "return", "reason": "not_over"}'), en.refusalBookPeriodReturnNotOver('Nov 1, 2026'));
    expect(words(en, '{"reason": "overlap"}'), en.refusalBookPeriodOverlap);
    expect(words(en, '{"reason": "something new"}'), en.bookPeriodsRefused);
    expect(words(en, 'no json'), en.bookPeriodsRefused);
  });

  test('a failed log never fails the export', () async {
    final commands = BookPeriodCommands(_Broken());
    await commands.logExport('ws', formatId: 'fec', year: 2025, content: 'x', documents: 1);
  });

  testWidgets('the sheet lists the closed year and its export; only an owner is offered the doors', (tester) async {
    final repo = seedDemoBookPeriods(_today);
    Future<void> open({required bool owner}) async {
      await _show(tester, repo, isOwner: owner);
    }

    await open(owner: false);
    expect(find.byKey(const ValueKey('book-period-demo-period-last-year')), findsOneWidget);
    expect(find.byKey(const ValueKey('book-export-demo-export-last-year')), findsOneWidget);
    expect(find.textContaining('FEC (France'), findsOneWidget, reason: 'by the name the person chose the format by');
    expect(find.byKey(const ValueKey('book-period-close')), findsNothing);
    expect(find.byKey(const ValueKey('book-period-reopen-demo-period-last-year')), findsNothing);

    await open(owner: true);
    expect(find.byKey(const ValueKey('book-period-close')), findsOneWidget);
    expect(find.byKey(const ValueKey('book-period-reopen-demo-period-last-year')), findsOneWidget);
  });

  testWidgets('reopening: no reason sends nothing, a reason reopens', (tester) async {
    final repo = seedDemoBookPeriods(_today);
    await _show(tester, repo);
    await _tap(tester, 'book-period-reopen-demo-period-last-year');
    await _tap(tester, 'book-period-reopen-save');
    expect(find.byKey(const ValueKey('book-period-reopen-invalid')), findsOneWidget);
    expect(repo.periods.single.closed, isTrue);

    await tester.enterText(find.byKey(const ValueKey('book-period-reason')), 'Error found');
    await _tap(tester, 'book-period-reopen-save');
    expect(repo.periods.single.closed, isFalse);
    expect(repo.periods.single.reopenReason, 'Error found');
  });

  testWidgets('closing: the next open month stands proposed, and the card says who closed it and when', (tester) async {
    final repo = seedDemoBookPeriods(_today);
    await _openClosing(tester, repo);
    expect(find.text('First day: Jan 1, 2026'), findsOneWidget);
    expect(find.text('Last day: Jan 31, 2026'), findsOneWidget);
    await _tap(tester, 'book-period-close-save');
    expect((repo.periods.last.from, repo.periods.last.to), (DateTime(2026), DateTime(2026, 1, 31)));
    expect(find.text('Closed by Ada Lindqvist on Oct 18, 2026'), findsOneWidget);
  });

  // Worked out by hand: 100.00 and 50.00 of fees are open in September, 150.00 for two people.
  Future<void> openWith(WidgetTester tester, FakeBookPeriodRepository repo, List<Override> more) async {
    await tester.pumpWidget(_app(
      const BookPeriodsView(workspaceId: 'ws', isOwner: true),
      [
        bookPeriodRepositoryProvider.overrideWithValue(repo),
        currentWorkspaceProvider.overrideWith((ref) async => const Workspace(id: 'ws', name: 'Atelier', countryCode: 'FR', currencyCode: 'EUR', inviteCode: 'x', defaultLocale: 'en', timezone: 'Europe/Paris')),
        ...more,
      ],
    ));
    await tester.pumpAndSettle();
    await _tap(tester, 'book-period-close');
  }

  ToInvoiceEntry fee(String id, int cents) =>
      (memberId: id, name: id, totalCents: cents, kind: InvoiceKind.subscription, wasMember: null);

  testWidgets('closing names the open fees and the differences first, and closes all the same', (tester) async {
    final repo = FakeBookPeriodRepository(today: _today);
    final asked = <String>[];
    await openWith(tester, repo, [
      monthToInvoiceProvider.overrideWith((ref, month) async {
        asked.add(month.period);
        return (toInvoice: [fee('anna', 10000), fee('ben', 5000)], charges: {'anna': 10000, 'ben': 5000}, unchecked: <String>{});
      }),
      closingDifferencesProvider.overrideWith((ref, days) async => (count: 4, known: true)),
    ]);
    expect(asked, ['2026-09'], reason: 'the month the chosen days lie in');
    expect(tester.widget<Text>(find.byKey(const ValueKey('book-period-open'))).data, allOf(contains('150.00'), contains('2 people')));
    expect(find.text('The check of these days found 4 differences.'), findsOneWidget);
    expect(find.byKey(const ValueKey('book-period-open-unknown')), findsNothing);
    await _tap(tester, 'book-period-close-save');
    expect(repo.periods, hasLength(1));
  });

  testWidgets('what could not be read is unknown, never nothing', (tester) async {
    await openWith(tester, FakeBookPeriodRepository(today: _today), [
      monthToInvoiceProvider.overrideWith((ref, month) async => (toInvoice: <ToInvoiceEntry>[], charges: <String, int>{}, unchecked: {'anna'})),
      closingDifferencesProvider.overrideWith((ref, days) async => (count: 0, known: false)),
    ]);
    expect(find.byKey(const ValueKey('book-period-open')), findsNothing);
    expect(find.byKey(const ValueKey('book-period-open-unknown')), findsOneWidget);
    expect(find.byKey(const ValueKey('book-period-differences-unknown')), findsOneWidget);
  });

  testWidgets('a month with nothing open warns of nothing', (tester) async {
    await openWith(tester, FakeBookPeriodRepository(today: _today), [
      monthToInvoiceProvider.overrideWith((ref, month) async => (toInvoice: <ToInvoiceEntry>[], charges: <String, int>{}, unchecked: <String>{})),
      closingDifferencesProvider.overrideWith((ref, days) async => (count: 0, known: true)),
    ]);
    expect(find.byIcon(Icons.warning_amber_outlined), findsNothing);
  });

  test('a period over the turn of a year asks for each month it touches', () {
    expect(monthsOf((workspaceId: 'ws', from: DateTime(2025, 11, 15), to: DateTime(2026, 1, 3))), ['2025-11', '2025-12', '2026-01']);
  });

  testWidgets('the first day opens after the last closed period, the last one at the end of that month; both end yesterday', (tester) async {
    final repo = FakeBookPeriodRepository(
      today: _today,
      periods: [_closed(DateTime(2026), DateTime(2026, 8, 31))],
    );
    await _openClosing(tester, repo);
    expect(find.textContaining('Oct 17, 2026'), findsOneWidget, reason: 'the last day somebody can choose is said');
    final first = await _calendar(tester, 'book-period-from');
    expect(first.initialDate, DateTime(2026, 9));
    expect(first.lastDate, DateTime(2026, 10, 17));
    await _takeDay(tester);
    final last = await _calendar(tester, 'book-period-to');
    expect(last.initialDate, DateTime(2026, 9, 30));
    expect(last.lastDate, DateTime(2026, 10, 17));
    await _takeDay(tester);
    await _tap(tester, 'book-period-close-save');
    expect(find.byType(AlertDialog), findsNothing);
    expect((repo.periods.last.from, repo.periods.last.to), (DateTime(2026, 9), DateTime(2026, 9, 30)));
    // what is closed now moves the proposal on
    await _tap(tester, 'book-period-close');
    expect((await _calendar(tester, 'book-period-from')).initialDate, DateTime(2026, 10));
  });

  testWidgets('with nothing closed yet the first day opens on the first of the month before', (tester) async {
    await _openClosing(tester, FakeBookPeriodRepository(today: _today));
    expect((await _calendar(tester, 'book-period-from')).initialDate, DateTime(2026, 9));
  });

  testWidgets('a later first day asks for the last day again', (tester) async {
    await _openClosing(tester, FakeBookPeriodRepository(today: _today));
    await _calendar(tester, 'book-period-to');
    await _takeDay(tester);
    expect(find.text('Last day: Sep 30, 2026'), findsOneWidget);
    final first = await _calendar(tester, 'book-period-from');
    first.onDateChanged(DateTime(2026, 10, 2));
    await tester.pumpAndSettle();
    await _takeDay(tester);
    expect(find.text('First day: Oct 2, 2026'), findsOneWidget);
    expect(find.text('Last day: –'), findsOneWidget);
    await _tap(tester, 'book-period-close-save');
    expect(find.byKey(const ValueKey('book-period-invalid')), findsOneWidget, reason: 'without a last day nothing is sent');
  });

  testWidgets('closed up to yesterday: no calendar, but the day from which something can be closed', (tester) async {
    await _show(tester, FakeBookPeriodRepository(
      today: _today,
      periods: [_closed(DateTime(2026), DateTime(2026, 10, 17))],
    ));
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('book-period-close'))).onPressed, isNull);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('book-period-nothing-yet'))).data,
      AppLocalizationsEn().bookPeriodsNothingYet('Oct 19, 2026'),
    );
  });

  testWidgets('the server refuses after all: its reason is said and the days stay', (tester) async {
    registerMoneyRefusals();
    // the server is a day behind the device
    final repo = FakeBookPeriodRepository(today: DateTime(2026, 9, 30));
    await _openClosing(tester, repo);
    await _calendar(tester, 'book-period-from');
    await _takeDay(tester);
    await _calendar(tester, 'book-period-to');
    await _takeDay(tester);
    await _tap(tester, 'book-period-close-save');
    expect(find.text(AppLocalizationsEn().refusalBookPeriodNotOver('Oct 1, 2026')), findsOneWidget);
    expect(find.text('Last day: Sep 30, 2026'), findsOneWidget);
    expect(repo.periods, isEmpty);
  });

  testWidgets('at 360 px and double text the sheet and the dialog hold in German', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 740)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final to in [DateTime(2026, 10, 17), DateTime(2026, 8, 31)]) {
      await _show(tester, FakeBookPeriodRepository(today: _today, periods: [_closed(DateTime(2026), to)]), locale: const Locale('de'));
    }
    await _tap(tester, 'book-period-close');
    expect(find.byKey(const ValueKey('book-period-close-body')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _Broken extends FakeBookPeriodRepository {
  _Broken() : super(today: DateTime(2026, 10, 18));

  @override
  Future<String?> recordExport(String workspaceId, BookExportRecord record) async =>
      throw Exception('offline');
}
