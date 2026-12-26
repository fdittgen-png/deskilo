// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2869 — the setup guide shows the one next action first, opens the
// screen where a step is done, folds what can wait, and says when every
// chosen milestone is reached. With the guide on, the settings cards give
// way to its resume banner.
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/screens/setup_guide_screen.dart';
import 'package:deskilo/features/workspace/presentation/widgets/local_setup_views.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setup_resume_banner.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

SetupStatus _status({bool done = false, bool goal = false}) => SetupStatus.fromJson({
  if (goal)
    'first_goal': {'goal': 'place_booking', 'steps': ['basics', 'places'], 'reached': false},
  'steps': [
    {
      'step': 'basics',
      'milestone': 'bookable',
      'required': true,
      'state': 'ready',
      'route': '/workspace-settings',
    },
    {
      'step': 'places',
      'milestone': 'bookable',
      'required': true,
      'state': done ? 'ready' : 'needs_configuration',
      'route': '/editor',
      'estimate_minutes': 10,
    },
    {
      'step': 'services',
      'milestone': 'money',
      'required': false,
      'state': 'needs_configuration',
      'route': '/services',
    },
  ],
  'milestones': [
    {
      'milestone': 'bookable',
      'applies': true,
      'required': 2,
      'ready': done ? 2 : 1,
      'reached': done,
    },
  ],
});

Future<List<String>> _pump(
  WidgetTester tester,
  SetupStatus status, {
  Widget? home,
  Set<WorkspaceFeature>? features,
}) async {
  final pushed = <String>[];
  GoRoute target(String path) => GoRoute(
    path: path,
    builder: (_, _) {
      pushed.add(path);
      return const Scaffold();
    },
  );
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => home ?? const SetupGuideScreen()),
      target('/editor'),
      target('/services'),
      target('/setup'),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          localSetup: FakeLocalSetupRepository(status: status),
        ),
        if (features != null)
          enabledFeaturesSyncProvider.overrideWithValue(features),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
  return pushed;
}

void main() {
  for (final state in ['needs_operator', 'unknown']) {
    testWidgets('$state does not claim an unfinished workspace is complete', (
      tester,
    ) async {
      final status = SetupStatus.fromJson({
        'steps': [
          {
            'step': 'online_payments',
            'milestone': 'money',
            'required': true,
            'state': state,
            'route': '/services',
          },
        ],
        'milestones': [
          {
            'milestone': 'money',
            'applies': true,
            'required': 1,
            'ready': 0,
            'reached': false,
          },
        ],
      });
      await _pump(tester, status);
      expect(find.byKey(const ValueKey('setup-guide-all-done')), findsNothing);
      expect(
        find.byKey(const ValueKey('setup-step-online_payments')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('setup-guide-until')),
        findsNothing,
        reason: 'an external wait or an unavailable check has no completion estimate',
      );
    });
  }

  testWidgets('workspace load failure offers a retry and opens the guide', (
    tester,
  ) async {
    var reads = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(
            localSetup: FakeLocalSetupRepository(status: _status()),
          ),
          currentWorkspaceProvider.overrideWith((ref) async {
            if (reads++ == 0) throw StateError('offline');
            return const Workspace(
              id: 'ws-1',
              name: 'Test',
              countryCode: 'FR',
              currencyCode: 'EUR',
              timezone: 'Europe/Paris',
              inviteCode: 'TEST',
            );
          }),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SetupGuideScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('setup-guide-workspace-unavailable')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('inline-banner-action')));
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(
      find.byKey(const ValueKey('setup-guide-next-places')),
      findsOneWidget,
    );
  });

  testWidgets('the next action comes first and opens where it is done', (
    tester,
  ) async {
    final pushed = await _pump(tester, _status());
    expect(find.text('Places on the plan'), findsOneWidget);
    expect(find.text('0 of 1 done'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setup-guide-next-places')));
    await tester.pump();
    await tester.pump();
    expect(pushed, ['/editor']);
  });

  // #3282 — the keyboard alone reaches the next task and opens it.
  testWidgets('Tab reaches the next task and Enter opens it', (tester) async {
    final pushed = await _pump(tester, _status());
    final next = find.byKey(const ValueKey('setup-guide-next-places'));
    bool focused() =>
        FocusManager.instance.primaryFocus?.context != null &&
        find
            .ancestor(
              of: find.byElementPredicate(
                (e) => e == FocusManager.instance.primaryFocus!.context,
              ),
              matching: next,
            )
            .evaluate()
            .isNotEmpty;
    var presses = 0;
    while (!focused() && presses < 40) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      presses++;
    }
    expect(focused(), isTrue, reason: 'Tab never reached the next task');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump();
    expect(pushed, ['/editor']);
  });

  testWidgets('what can wait is folded under Later, what is done under Done', (tester) async {
        tester.view
      ..physicalSize = const Size(800, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pump(tester, _status());
    expect(find.byKey(const ValueKey('setup-guide-later')), findsOneWidget);
    expect(find.byKey(const ValueKey('setup-guide-done')), findsOneWidget);
    expect(find.text('Services'), findsNothing, reason: 'folded until opened');
  });

  testWidgets(
    'with the guide on, the settings show its banner, not the cards',
    (tester) async {
      final pushed = await _pump(
        tester,
        _status(goal: true),
        home: Scaffold(body: Column(children: setupReadinessCards('ws-1'))),
        features: {WorkspaceFeature.setupGuide},
      );
      expect(find.byKey(const ValueKey('setup-resume-banner')), findsOneWidget);
      expect(find.textContaining('Next: Places on the plan'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('setup-resume-open')));
      await tester.pump();
      await tester.pump();
      expect(pushed, ['/setup']);
    },
  );

  testWidgets('compact, the banner is one dense text without a title', (
    tester,
  ) async {
    await _pump(
      tester,
      _status(goal: true),
      home: const Scaffold(
        body: SetupResumeBanner(workspaceId: 'ws-1', compact: true),
      ),
      features: {WorkspaceFeature.setupGuide},
    );
    final tile = tester.widget<ListTile>(
      find.descendant(
        of: find.byKey(const ValueKey('setup-resume-banner')),
        matching: find.byType(ListTile),
      ),
    );
    expect(tile.dense, isTrue);
    expect(tile.title, isNull);
    expect(find.text('Take your first booking of a place: 1 of 2 done · Next: Places on the plan'), findsOneWidget);
  });

  testWidgets('with the guide off, the settings keep their cards', (
    tester,
  ) async {
    await _pump(
      tester,
      _status(),
      home: Scaffold(body: Column(children: setupReadinessCards('ws-1'))),
      features: const {},
    );
    expect(find.byKey(const ValueKey('setup-resume-banner')), findsNothing);
  });
}
