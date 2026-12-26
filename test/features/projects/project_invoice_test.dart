// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5012 (S3) -- from a project to its invoice, on the Demo's own composition: the project's page offers Invoice while
// it has open time or sales; the tap puts the recorded time (its hours at the hourly net) and the sales (one piece at
// their net), each named after the project, into one sales draft, and the invoice editor opens over it with those
// lines. Every entry billed names the draft, so Invoice is offered no more; a refusal is said and nothing opens.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/business_day_providers.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_invoice_screen.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/domain/project_rules.dart';
import 'package:deskilo/features/projects/presentation/project_record_screen.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart' show PinnedDayBoundaries;
import 'projects_fixture.dart' show FakeProjectDoor, en, entry, pumpProjects, settle;

/// The Demo keeps timers running, so the screen never idles: a few frames are all a tap needs.
Future<void> _frames(WidgetTester tester, [int n = 6]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  test('the invoice holds the open time and sales, never an event, a partner or what was billed', () {
    ProjectEntry e(String id, ProjectKind kind, {String? invoice}) =>
        ProjectEntry(id: id, project: 'p', kind: kind, label: id, day: '2026-12-01', minutes: 60, invoice: invoice);
    final kept = projectInvoiceable([
      e('t', ProjectKind.time),
      e('s', ProjectKind.sale),
      e('ev', ProjectKind.event),
      e('pa', ProjectKind.partner),
      e('pu', ProjectKind.purchase),
      e('billed', ProjectKind.time, invoice: 'd-1'),
    ]);
    expect(kept.map((x) => x.id), ['t', 's']);
  });

  testWidgets('from a project to its invoice draft: the time and the sale are its lines, named after the project',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late ProviderContainer container;
    late String w;
    await tester.runAsync(() async {
      final fixture = DemoFixture.build();
      container = ProviderContainer(overrides: [
        ...demoOverrides(fixture),
        dayBoundarySchedulerProvider.overrideWithValue(const PinnedDayBoundaries()),
      ])..listen(currentWorkspaceProvider, (_, _) {});
      w = (await container.read(currentWorkspaceProvider.future))!.id;
      final members = await container.read(workspaceMembersProvider.future);
      await container.read(memberNamesProvider.future);
      final customer = members.firstWhere((m) => m.status == MemberStatus.active && !m.isKiosk).id;
      final door = container.read(projectCommandProvider);
      await door(w, 'create', {
        'id': 'p-1', 'title': 'Website', 'category': 'Design', 'category_id': null, 'customer': customer,
        'starts': '2026-11-01', 'ends': null, 'hours': 10, 'budget': '1000',
      });
      await door(w, 'add', {
        'id': 's-1', 'project': 'p-1', 'kind': 'Sale', 'label': 'Hosting', 'day': '2026-11-03', 'minutes': 1, 'sell': '120',
      });
      await door(w, 'add', {
        'id': 't-1', 'project': 'p-1', 'kind': 'Time', 'label': 'Draft', 'day': '2026-11-10', 'minutes': 90, 'sell': '80',
      });
      container.listen(projectWorkProvider((workspaceId: w, project: 'p-1')), (_, _) {});
      await container.read(projectWorkProvider((workspaceId: w, project: 'p-1')).future);
    });
    addTearDown(container.dispose);
    final router = GoRouter(
      initialLocation: '${Routes.moneyProjects}/p-1',
      routes: [
        GoRoute(
          path: '${Routes.moneyProjects}/:id',
          builder: (_, state) => ProjectRecordScreen(projectId: state.pathParameters['id']!),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
        ),
      ),
    );
    for (var i = 0; i < 60 && find.byKey(const ValueKey('project-invoice')).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.byKey(const ValueKey('project-invoice')), findsOneWidget);
    expect(find.text(en.projectsInvoice), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('project-invoice')));
    await _frames(tester, 10);
    expect(find.byType(StandaloneInvoiceScreen), findsNothing, reason: 'first the person chooses the work');
    // the Demo's day lies before this work, so nothing is ticked yet
    await tester.tap(find.byKey(const ValueKey('project-choice-all')));
    await _frames(tester);
    await tester.tap(find.byKey(const ValueKey('project-choice-create')));
    for (var i = 0; i < 60 && find.byType(StandaloneInvoiceScreen).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await _frames(tester, 10);

    expect(find.byType(StandaloneInvoiceScreen), findsOneWidget, reason: 'the invoice editor opens over the draft');
    final descriptions = [
      for (final key in ['standalone-line-0-description', 'standalone-line-1-description'])
        tester.widget<TextField>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TextField))).controller!.text,
    ];
    expect(descriptions, ['Website · Draft', 'Website · Hosting'], reason: 'the time first, each named after the project');
    String field(String key) =>
        tester.widget<TextField>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TextField))).controller!.text;
    expect(num.parse(field('standalone-line-0-quantity')), 1.5, reason: '90 minutes are 1.5 hours');
    expect(num.parse(field('standalone-line-0-price')), 80);
    expect(num.parse(field('standalone-line-1-quantity')), 1, reason: 'a sale is one piece');
    expect(num.parse(field('standalone-line-1-price')), 120);
    expect(find.byKey(const ValueKey('standalone-line-2-description')), findsNothing);

    final book = await tester.runAsync(() => container.read(projectWorkProvider((workspaceId: w, project: 'p-1')).future));
    final own = book!.entriesOf('p-1'); // the Demo has a project of its own
    expect(own.map((e) => e.invoice).toSet(), hasLength(1), reason: 'both entries name the one draft');
    expect(own.first.invoice, isNotNull);
    expect(projectInvoiceable(own), isEmpty, reason: 'nothing is invoiced twice');
  });

  testWidgets('a refused invoice is said, and nothing opens', (tester) async {
    final door = FakeProjectDoor(entries: [entry('t-1', 'Time')])..refused.add('invoice');
    await pumpProjects(tester, door, at: '${Routes.moneyProjects}/p-1', size: const Size(1280, 1600));
    await tester.tap(find.byKey(const ValueKey('project-invoice')));
    await settle(tester);
    expect(door.callsOf('invoice').single.$2, {'project': 'p-1', 'request_id': isNotEmpty});
    expect(find.text(en.projectsChangeRefused), findsOneWidget);
    expect(find.byType(StandaloneInvoiceScreen), findsNothing);
  });

  testWidgets('a project whose work is all billed offers no Invoice', (tester) async {
    final door = FakeProjectDoor(entries: [entry('t-1', 'Time', invoice: 'd-1'), entry('e-1', 'Event', sell: null)]);
    await pumpProjects(tester, door, at: '${Routes.moneyProjects}/p-1', size: const Size(1280, 1600));
    expect(find.byKey(const ValueKey('project-add-time')), findsOneWidget);
    expect(find.byKey(const ValueKey('project-invoice')), findsNothing);
  });

  test('the invoice asked for again under its id is the same draft; for another project the id is refused', () async {
    final container = ProviderContainer(overrides: [
      ...demoOverrides(DemoFixture.build()),
      dayBoundarySchedulerProvider.overrideWithValue(const PinnedDayBoundaries()),
    ])..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    final w = (await container.read(currentWorkspaceProvider.future))!.id;
    final members = await container.read(workspaceMembersProvider.future);
    final customer = members.firstWhere((m) => m.status == MemberStatus.active && !m.isKiosk).id;
    final door = container.read(projectCommandProvider);
    for (final id in ['p-1', 'p-2']) {
      await door(w, 'create', {
        'id': id, 'title': 'Website', 'category': null, 'category_id': null, 'customer': customer,
        'starts': '2026-11-01', 'ends': null, 'hours': null, 'budget': null, //
      });
    }
    await door(w, 'add', {
      'id': 's-1', 'project': 'p-1', 'kind': 'Sale', 'label': 'Hosting', 'day': '2026-11-03', 'minutes': 1, 'sell': '120', //
    });
    final first = await door(w, 'invoice', {'project': 'p-1', 'request_id': 'r-1'});
    final again = await door(w, 'invoice', {'project': 'p-1', 'request_id': 'r-1'});
    expect(first['replayed'], isNull);
    expect(again['replayed'], isTrue);
    expect(again['draft_id'], first['draft_id']);
    await expectLater(
      door(w, 'invoice', {'project': 'p-2', 'request_id': 'r-1'}),
      throwsA(isA<Refusal>().having((r) => r.code, 'code', DkCode.dkg30)),
    );
  });
}
