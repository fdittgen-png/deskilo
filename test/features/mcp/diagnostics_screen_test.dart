// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4731 T3 -- the operator's Diagnostics page, at a phone and at a desk window: the error reports under Errors; under
// Performance the forms of the window, the slowest first, how often and how long; a tap opens where one form's time went
// and its longest waits; the window is chosen; with nothing sent yet, it says why; and only the installation's operator
// finds the way in from the places page.
import 'package:deskilo/core/demo/data/instance_repository.dart';
import 'package:deskilo/features/mcp/presentation/diagnostics_screen.dart';
import 'package:deskilo/features/workspace/domain/instance_responsibles.dart';
import 'package:deskilo/features/workspace/domain/instance_trace_report.dart';
import 'package:deskilo/features/workspace/domain/instance_trace_timings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

FakeInstanceRepository _repo() {
  final repo =
      FakeInstanceRepository(
          state: const InstanceResponsibles(you: InstanceRole.owner),
        )
        ..overview = const TimingOverview(
          forms: [
            (route: '/bi', opened: 12, p50Ms: 900, p95Ms: 4200),
            (route: '/calendar', opened: 40, p50Ms: 300, p95Ms: 700),
          ],
          longestTasks: [
            (
              route: '/bi',
              kind: TimingKind.task,
              label: 'bi report pdf',
              count: 3,
              totalMs: 9000,
              p95Ms: 3800,
              maxMs: 4000,
            ),
          ],
        );
  repo.breakdowns['/bi'] = FormBreakdown(
    route: '/bi',
    parts: const [
      (
        route: '/bi',
        kind: TimingKind.rpc,
        label: 'rpc/kpi_batch_v1',
        count: 12,
        totalMs: 6000,
        p95Ms: 1200,
        maxMs: 1500,
      ),
    ],
    longest: [
      (
        kind: TimingKind.rpc,
        label: 'rpc/kpi_batch_v1',
        startedMs: 40,
        durationMs: 1500,
        reportedAt: DateTime.utc(2026, 12, 8),
      ),
    ],
  );
  repo.traceReportRows.add(
    InstanceTraceReport(
      id: 'r1',
      reportedAt: DateTime.utc(2026, 12, 8, 9),
      appVersion: '3.4.0',
      platform: 'android',
      failureType: 'StateError',
      stack: 'at main',
    ),
  );
  return repo;
}

Future<void> _pump(
  WidgetTester tester,
  Size size,
  FakeInstanceRepository repo,
) async {
  await pumpApp(
    tester,
    const DiagnosticsScreen(),
    size: size,
    overrides: standardTestOverrides(instance: repo),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final (name, size) in [
    ('a phone', const Size(390, 844)),
    ('a desk window', const Size(1440, 900)),
  ]) {
    testWidgets(
      'on $name: the errors, then the forms slowest first, and where one form\'s time went',
      (tester) async {
        await _pump(tester, size, _repo());
        expect(
          find.text('StateError'),
          findsOneWidget,
          reason: 'the error reports first',
        );

        await tester.tap(
          find.byKey(const ValueKey('diagnostics-tab-performance')),
        );
        await tester.pumpAndSettle();
        final bi = tester.getTopLeft(
          find.byKey(const ValueKey('diagnostics-form-/bi')),
        );
        final calendar = tester.getTopLeft(
          find.byKey(const ValueKey('diagnostics-form-/calendar')),
        );
        expect(bi.dy < calendar.dy, isTrue, reason: 'the slowest first');
        expect(find.textContaining('Opened 12 times'), findsOneWidget);
        expect(find.textContaining('slow 4200 ms'), findsOneWidget);
        expect(
          find.textContaining('bi report pdf'),
          findsOneWidget,
          reason: 'the longest tasks',
        );

        await tester.tap(find.byKey(const ValueKey('diagnostics-form-/bi')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('diagnostics-breakdown')),
          findsOneWidget,
        );
        expect(find.textContaining('rpc/kpi_batch_v1'), findsWidgets);
        expect(find.textContaining('6000 ms in all'), findsOneWidget);
      },
    );
  }

  testWidgets('the window is chosen; with nothing sent yet the page says why', (
    tester,
  ) async {
    final repo = FakeInstanceRepository(
      state: const InstanceResponsibles(you: InstanceRole.owner),
    );
    await _pump(tester, const Size(1440, 900), repo);
    await tester.tap(find.byKey(const ValueKey('diagnostics-tab-performance')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('diagnostics-none')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('diagnostics-window-24')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ChoiceChip>(
            find.byKey(const ValueKey('diagnostics-window-24')),
          )
          .selected,
      isTrue,
    );
  });

  // Every width the page is laid out for, with larger letters, in German too.
  for (final width in [390.0, 768.0, 1440.0]) {
    for (final locale in const [Locale('en'), Locale('de')]) {
      testWidgets(
        'at ${width.toInt()} px in ${locale.languageCode} a report is headed by the name of what failed',
        (tester) async {
          final repo = FakeInstanceRepository()
            ..traceReportRows.addAll([
              InstanceTraceReport(
                id: 'named',
                reportedAt: DateTime.utc(2026, 12, 26, 9),
                appVersion: '3.5.0',
                platform: 'web',
                failureType: 'provider/minified:ci',
                source: 'conversationParticipantsProvider',
                stack: 'at main',
              ),
              InstanceTraceReport(
                id: 'nameless',
                reportedAt: DateTime.utc(2026, 12, 26, 8),
                appVersion: '3.4.0',
                platform: 'web',
                failureType: 'money/StateError',
                stack: 'at main',
              ),
            ]);
          await pumpApp(
            tester,
            const DiagnosticsScreen(),
            size: Size(width, 900),
            locale: locale,
            textScale: 1.3,
            overrides: standardTestOverrides(instance: repo),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          Finder inTile(String id, String text) => find.descendant(
            of: find.byKey(ValueKey('instance-error-report-$id')),
            matching: find.text(text),
          );
          final name = inTile('named', 'conversationParticipantsProvider');
          final kind = inTile('named', 'provider/minified:ci');
          expect(name, findsOneWidget);
          expect(
            tester.getTopLeft(name).dy,
            lessThan(tester.getTopLeft(kind).dy),
            reason: 'the kind of the error is the line below',
          );
          expect(tester.getBottomRight(name).dx, lessThanOrEqualTo(width));
          // Without a name the kind stays the title, and is said once.
          expect(inTile('nameless', 'money/StateError'), findsOneWidget);
        },
      );
    }
  }
}
