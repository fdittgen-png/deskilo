// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2051 — the open-data import: every day a checkbox, the server's verdict
// shown, only the days the owner kept sent, and an unreachable source
// said as such.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/workspace/domain/closure_day.dart';
import 'package:deskilo/features/workspace/domain/holiday_import.dart';
import 'package:deskilo/features/workspace/presentation/screens/availability_screen.dart';
import 'package:deskilo/features/workspace/providers/holiday_import_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

class _FakeSource implements HolidaySource {
  _FakeSource({this.down = false, this.regional = true});

  bool down;

  /// False: the source lists no region this year (#5119).
  final bool regional;
  int calls = 0;

  @override
  Future<List<ImportedHoliday>> fetch(String country, int year) async {
    calls++;
    if (down) throw const HolidaySourceUnavailable('offline');
    return [
      (
        day: DateTime(year),
        localName: 'Neujahr',
        name: "New Year's Day",
        regions: const <String>[],
      ),
      (
        day: DateTime(year, 1, 6),
        localName: 'Heilige Drei Könige',
        name: 'Epiphany',
        regions: regional ? const ['DE-BY'] : const <String>[],
      ),
      (
        day: DateTime(year, 3, 8),
        localName: 'Frauentag',
        name: "Women's Day",
        regions: regional ? const ['XX-99', 'DE-BW'] : const <String>[],
      ),
      (
        day: DateTime(year, 5),
        localName: 'Tag der Arbeit',
        name: 'Labour Day',
        regions: const <String>[],
      ),
      (
        day: DateTime(year, 7),
        localName: 'Sommertag',
        name: 'Summer day',
        regions: const <String>[],
      ),
      (
        day: DateTime(year, 12, 25),
        localName: 'Weihnachtstag',
        name: 'Christmas Day',
        regions: const <String>[],
      ),
    ];
  }
}

Future<void> _open(
  WidgetTester tester,
  FakeWorkspaceRepository workspace,
  HolidaySource source,
) async {
  await tester.binding.setSurfaceSize(const Size(800, 2700));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: workspace),
        holidaySourceProvider.overrideWithValue(source),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final context = tester.element(find.byType(Scaffold).first);
  unawaited(GoRouter.of(context).push('/availability'));
  await tester.pumpAndSettle();
}

FakeWorkspaceRepository _workspace({bool importOn = true}) =>
    FakeWorkspaceRepository.withWorkspace(
      featureFlags: {'publicHolidays': true, 'holidayImport': importOn},
    );

const _tile = ValueKey('availability-holiday-import');

Future<void> _openSheet(WidgetTester tester) async {
    await tester.scrollUntilVisible(find.byKey(_tile), 200,
        scrollable: find.descendant(of: find.byType(AvailabilityScreen), matching: find.byType(Scrollable)).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_tile));
    await tester.pumpAndSettle();
}

void main() {
  testWidgets('the action is absent until the feature is asked for', (
    tester,
  ) async {
    final source = _FakeSource();
    await _open(tester, _workspace(importOn: false), source);
    expect(find.byKey(_tile), findsNothing);
    expect(source.calls, 0);
  });

  testWidgets('the owner unticks a day; only the kept days are imported', (
    tester,
  ) async {
    final workspace = _workspace();
    await _open(tester, workspace, _FakeSource());
    await _openSheet(tester);

    final preview = workspace.holidayImportCalls.single;
    expect(preview.apply, isFalse, reason: 'opening the sheet writes nothing');
    expect([find.byTooltip('Previous year').evaluate().length, find.byTooltip('Next year').evaluate().length], [1, 1]);
    expect(workspace.closureDays, isEmpty);
    final y = preview.days.first.day.year;
    expect(preview.days.map((d) => d.name), [
      'Neujahr',
      'Tag der Arbeit',
      'Sommertag',
      'Weihnachtstag',
    ], reason: 'nationwide only until a region is chosen');

    // Labour Day stays open: the owner unticks it.
    await tester.tap(find.byKey(ValueKey('holiday-import-day-$y-05-01')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('holiday-import-confirm')));
    await tester.pumpAndSettle();

    final apply = workspace.holidayImportCalls.last;
    expect(apply.apply, isTrue);
    expect(apply.scope.region, isNull);
    expect(apply.days.where((d) => d.keep).map((d) => d.name), [
      'Neujahr',
      'Sommertag',
      'Weihnachtstag',
    ]);
    expect(workspace.closureDays.map((c) => c.reason), [
      'Neujahr',
      'Sommertag',
      'Weihnachtstag',
    ]);
  });

  testWidgets('an invoiced month or an existing day cannot be ticked', (
    tester,
  ) async {
    final workspace = _workspace();
    workspace.invoicedMonths.add('${kTestNow.year}-07');
    await _open(tester, workspace, _FakeSource());

    await _openSheet(tester);
    final year = workspace.holidayImportCalls.single.days.first.day.year;
    final summer = tester.widget<CheckboxListTile>(
      find.byKey(ValueKey('holiday-import-day-$year-07-01')),
    );
    expect(summer.value, isFalse);
    expect(summer.onChanged, isNull);
    expect(
      find.textContaining('$year-07'),
      findsWidgets,
      reason: 'the refused month is named',
    );
  });

  testWidgets('an unreachable source is said, and retried on demand', (
    tester,
  ) async {
    final workspace = _workspace();
    final source = _FakeSource(down: true);
    await _open(tester, workspace, source);

    await _openSheet(tester);
    expect(
      find.byKey(const ValueKey('holiday-import-unavailable')),
      findsOneWidget,
    );
    expect(workspace.holidayImportCalls, isEmpty);

    source.down = false;
    await tester.tap(find.byKey(const ValueKey('holiday-import-retry')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('holiday-import-unavailable')),
      findsNothing,
    );
    expect(workspace.holidayImportCalls.single.apply, isFalse);
  });

  testWidgets('the region picker shows names, code beside, sorted by name', (
    tester,
  ) async {
    final workspace = _workspace();
    await _open(tester, workspace, _FakeSource());
    await _openSheet(tester);

    await tester.tap(find.byKey(const ValueKey('holiday-import-region')));
    await tester.pumpAndSettle();
    Finder entry(String name) => find.textContaining(name);
    final bw = tester.getTopLeft(entry('Baden-Württemberg').last).dy;
    final by = tester.getTopLeft(entry('Bayern').last).dy;
    final unknown = tester.getTopLeft(entry('XX-99').last).dy;
    expect(bw, lessThan(by), reason: 'sorted by name, not by code');
    expect(by, lessThan(unknown), reason: 'the unknown code sorts by itself');
    expect(
      find.textContaining('Bayern  DE-BY', findRichText: true),
      findsWidgets,
      reason: 'the code is the secondary text beside the name',
    );
    expect(
      find.textContaining('XX-99  XX-99', findRichText: true),
      findsNothing,
      reason: 'a code without a name is shown once, as itself',
    );
  });

  testWidgets('a re-import names the renamed and the dropped days, and ticks '
      'no new day (#5119)', (tester) async {
    final workspace = _workspace();
    final y = kTestNow.year;
    ClosureDay imported(String id, DateTime day, String reason) => ClosureDay(
      id: id,
      workspaceId: 'ws-1',
      day: day,
      reason: reason,
      source: holidaySourceName,
      sourceYear: y,
      refreshedAt: DateTime(y, 1, 2),
    );
    workspace.closureDays.addAll([
      // Renamed by the source since: it lists "Weihnachtstag".
      imported('xmas', DateTime(y, 12, 25), 'Christtag'),
      // No longer listed by the source.
      imported('gone', DateTime(y, 10, 3), 'Einheit'),
    ]);
    await _open(tester, workspace, _FakeSource());
    await _openSheet(tester);

    expect(workspace.holidayImportCalls.single.scope.year, y);
    expect(find.byKey(const ValueKey('holiday-import-last-refresh')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('holiday-import-removed')),
        findsOneWidget);
    expect(find.textContaining('Einheit'), findsWidgets);
    final xmas = tester.widget<CheckboxListTile>(
      find.byKey(ValueKey('holiday-import-day-$y-12-25')),
    );
    expect(xmas.value, isTrue, reason: 'a renamed day starts ticked');
    final newYear = tester.widget<CheckboxListTile>(
      find.byKey(ValueKey('holiday-import-day-$y-01-01')),
    );
    expect(newYear.value, isFalse,
        reason: 'a day the owner removed to stay open is not ticked again');
    expect(newYear.onChanged, isNotNull);

    await tester.tap(find.byKey(const ValueKey('holiday-import-confirm')));
    await tester.pumpAndSettle();
    expect(
      workspace.closureDays.map((c) => (c.id, c.reason)),
      containsAll([('xmas', 'Weihnachtstag'), ('gone', 'Einheit')]),
      reason: 'the rename is written, the dropped day is kept',
    );
    expect(workspace.closureDays.where((c) => c.day == DateTime(y)), isEmpty);
  });

  testWidgets('a regional country with no region this year says the regions '
      'are unknown (#5119)', (tester) async {
    final workspace = _workspace();
    await _open(tester, workspace, _FakeSource(regional: false));
    await _openSheet(tester);
    expect(
      find.byKey(const ValueKey('holiday-import-coverage-unknown')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('holiday-import-region')), findsNothing);
  });

  testWidgets('an imported closure day says where it came from (#5119)', (
    tester,
  ) async {
    final workspace = _workspace();
    final y = kTestNow.year;
    workspace.closureDays.add(ClosureDay(
      id: 'imported',
      workspaceId: 'ws-1',
      day: DateTime(y, 12, 26),
      reason: 'Zweiter Weihnachtstag',
      source: holidaySourceName,
      sourceYear: y,
      sourceRegion: 'DE-BY',
      refreshedAt: DateTime(y, 1, 2),
    ));
    await _open(tester, workspace, _FakeSource());
    final provenance =
        find.textContaining('$holidaySourceName ($y, Bayern)', findRichText: true);
    final page = find.descendant(of: find.byType(AvailabilityScreen), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.byKey(_tile), 200, scrollable: page);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(provenance, 200, scrollable: page);
    expect(provenance, findsOneWidget);
  });
}
