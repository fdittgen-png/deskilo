// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 8 -- the till's pages on the kit, measured at 390 and 1440 with the Demo's till: the reasons, the
// categories, the journal and the receipts as Records pages (their table taking the work area at the desk, cards on a
// phone, the main action worded in the bar and never a floating button), the day close a dashboard over its table, and
// the till itself and its layout editor as tasks. With SHEET=1 each case writes its sheet to build/sheets/till/.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/ui/kit/records_table_parts.dart';
import 'package:deskilo/features/money/domain/cash_reason.dart';
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/domain/till_category.dart';
import 'package:deskilo/features/money/domain/till_day.dart';
import 'package:deskilo/features/money/providers/business_day_provider.dart';
import 'package:deskilo/features/money/providers/till_journal_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/demo_journey.dart';
import 'desk_walk_kit.dart';
import 'experience_guards.dart';

const _desk = Size(1440, 900);
const _phone = Size(390, 844);

/// One till page of the slice: its address, its kind and its sheet's name.
typedef _Page = ({String path, PageKind kind, String sheet});

const List<_Page> _pages = [
  (path: '/till', kind: PageKind.task, sheet: 'till'),
  (path: '/till/layout/demo-till-front', kind: PageKind.task, sheet: 'layout'),
  (path: '/till/reasons', kind: PageKind.records, sheet: 'reasons'),
  (path: '/till/categories', kind: PageKind.records, sheet: 'categories'),
  (path: '/till/bills', kind: PageKind.task, sheet: 'bills'),
  (path: '/till/journal', kind: PageKind.records, sheet: 'journal'),
  (path: '/till/day', kind: PageKind.dashboard, sheet: 'day'),
  (path: '/till/receipts', kind: PageKind.records, sheet: 'receipts'),
];

/// The tables of the slice: their rows and headers, for the guards' row heights and table share.
const List<Type> _tableTypes = [
  RecordsHeader<CashReason>,
  RecordsHeader<TillCategory>,
  RecordsHeader<TillPeriodClose>,
  RecordsHeader<DayCloseRow>,
  RecordsHeader<CounterBookReceipt>,
];

const List<Type> _rowTypes = [
  ..._tableTypes,
  RecordRow<CashReason>,
  RecordRow<TillCategory>,
  RecordRow<TillPeriodClose>,
  RecordRow<DayCloseRow>,
  RecordRow<CounterBookReceipt>,
];

/// [path] of the Demo's reference business (opened from its till), its owner signed in, at [size].
Future<String> _open(WidgetTester tester, String path, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final journey = DemoJourney.start();
  addTearDown(journey.dispose);
  journey.root.read(pendingDemoLinkProvider.notifier).hold(DemoLink.parse({'space': 'pezenas', 'persona': 'owner', 'to': '/till/drawer'}));
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  // the journal is measured with a period on it: last month, closed and signed
  if (path == '/till/journal') {
    await tester.runAsync(
      () => container.read(tillJournalPortProvider).closePeriod(
        'ws-1',
        requestId: 'guard-close',
        kind: TillPeriodKind.month,
        period: TillPeriodKind.month.periodBefore(container.read(businessDayProvider)),
      ),
    );
  }
  container.read(routerProvider).go(path);
  await tester.pumpAndSettle();
  return container.read(routerProvider).routeInformationProvider.value.uri.path;
}

void main() {
  setUpAll(() => loadSheetFonts(always: true));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final p in _pages) {
    testWidgets('${p.path} at 1440: the desk guards hold, no floating button', (tester) async {
      final semantics = tester.ensureSemantics();
      expect(await _open(tester, p.path, _desk), p.path, reason: 'the page, not where the router sent the owner');
      final details = <String>[];
      expect(
        deskGuardProblems(tester, kind: p.kind, size: _desk, rowTypes: _rowTypes, tableTypes: _tableTypes, details: details),
        isEmpty,
        reason: details.join('\n'),
      );
      if (p.kind == PageKind.records) {
        expect(_tableTypes.any((t) => find.byType(t).evaluate().isNotEmpty), isTrue, reason: 'a table, not cards');
      }
      expect(find.byType(FloatingActionButton), findsNothing);
      await writeSheet(tester, sheet: 'till', name: '${p.sheet}-1440');
      semantics.dispose();
    });

    testWidgets('${p.path} at 390: the phone guards hold, no floating button', (tester) async {
      final semantics = tester.ensureSemantics();
      expect(await _open(tester, p.path, _phone), p.path);
      final details = <String>[];
      expect(phoneProblems(tester, details), isEmpty, reason: details.join('\n'));
      expect(find.byKey(const ValueKey('records-rows')), findsNothing, reason: 'cards on a phone');
      expect(find.byType(FloatingActionButton), findsNothing);
      await writeSheet(tester, sheet: 'till', name: '${p.sheet}-390');
      semantics.dispose();
    });
  }
}
