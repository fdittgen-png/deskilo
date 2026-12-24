// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 — the levels screen remembers: applying stores the answers and the
// levels on the server, and the screen opens with them again (any device
// reads the same store); answers someone else saved meanwhile are shown,
// never overwritten; and beside the questions stands what the law of the
// space's country asks, from the tax reference data, with "ask your
// accountant" where nobody confirmed it.
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/core/demo/demo_entry.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/presentation/demo_workspace.dart';
import 'package:deskilo/core/links/link_launcher.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/workspace/domain/local_setup.dart';
import 'package:deskilo/features/workspace/domain/setup_level_change.dart';
import 'package:deskilo/features/workspace/domain/setup_level_demo.dart';
import 'package:deskilo/features/workspace/domain/setup_levels.dart';
import 'package:deskilo/features/workspace/domain/setup_opening.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/screens/setup_levels_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// #3713 -- a server that writes a level change whole, answering [outcome].
class _Whole extends FakeLocalSetupRepository {
  _Whole(this.outcome);
  final SetupLevelsOutcome outcome;
  int calls = 0;

  @override
  Future<SetupLevelsApplied> applySetupLevelsWhole(String workspaceId, SetupLevelsRequest request) async {
    calls++;
    return SetupLevelsApplied(outcome, moved: outcome == SetupLevelsOutcome.flagsMoved ? const ['invoicing'] : const []);
  }
}

Future<void> _pump(
  WidgetTester tester,
  FakeLocalSetupRepository local,
  FakeWorkspaceRepository workspace, {
  List<Uri>? opened,
  bool inDemo = false,
}) async {
  tester.view.physicalSize = const Size(900, 9000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpApp(
    tester,
    inDemo
        ? DemoEnvironment(
            persona: DemoPersona.owner,
            onReset: () {},
            onViewAs: (_) {},
            onLeave: () {},
            child: const SetupLevelsScreen(),
          )
        : const SetupLevelsScreen(),
    overrides: [
      ...standardTestOverrides(workspace: workspace, localSetup: local),
      if (opened != null)
        linkLauncherProvider.overrideWithValue((uri) async {
          opened.add(uri);
          return true;
        }),
    ],
  );
  await tester.pumpAndSettle();
  for (final (key, child) in [
    ('setup-questions-money', 'setup-question-issue_invoices'),
    ('setup-questions-operations', 'setup-question-keep_books'),
    ('setup-choices-advanced', 'setup-level-bookings'),
  ]) {
    if (find.byKey(ValueKey(child)).evaluate().isEmpty) {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

/// Applies, saying yes when switching something off asks first.
Future<void> _apply(WidgetTester tester) async {
  await _tap(tester, 'setup-levels-apply');
  // An Iterable never matches a list pattern: ask whether it is empty.
  if (find
      .byKey(const ValueKey('setup-levels-confirm-off-yes'))
      .evaluate()
      .isNotEmpty) {
    await _tap(tester, 'setup-levels-confirm-off-yes');
  }
}

bool _answer(WidgetTester tester, String question) => tester
    .widget<SwitchListTile>(find.byKey(ValueKey('setup-question-$question')))
    .value;

void main() {
  testWidgets(
    'opening old saved choices does not undo newer workspace settings',
    (tester) async {
      final local = FakeLocalSetupRepository();
      final workspace = FakeWorkspaceRepository.withWorkspace();
      final current = currentSetupLevels(
        resolveEnabledFeatures(workspace.workspaces.first.featureFlags),
      );
      expect(current[SetupProcess.bookings], isNot('resources'));
      await local.saveSetupJourney(
        'ws-1',
        answers: const SetupAnswers(),
        levels: {SetupProcess.bookings: 'resources'},
        expectedVersion: null,
        requestId: 'older-choice',
      );
      await _pump(tester, local, workspace);
      expect(
        tester
            .widget<AppCompactDropdown<String>>(
              find.byKey(const ValueKey('setup-level-bookings')),
            )
            .value,
        current[SetupProcess.bookings],
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('setup-levels-apply')),
            )
            .onPressed,
        isNull,
      );
    },
  );

  testWidgets('applying remembers the answers and the levels, and the '
      'screen opens with them again', (tester) async {
    final local = FakeLocalSetupRepository();
    final workspace = FakeWorkspaceRepository.withWorkspace();
    await _pump(tester, local, workspace);
    expect(_answer(tester, 'pay_online'), isFalse);
    final stored = resolveEnabledFeatures(workspace.workspaces.first.featureFlags);
    final opened = setupOpeningOf(saved: null, stored: stored, kinds: null).answers;

    await _tap(tester, 'setup-question-pay_online');
    await _apply(tester);

    final saved = (await local.setupJourney('ws-1'))!;
    expect(saved.version, 1);
    expect(saved.answers, SetupAnswers({...opened.yes, 'pay_online'}));
    expect(saved.levels[SetupProcess.payments], 'online');
    // a process the answer does not name stays at what the business does
    final before = currentSetupLevels(stored);
    for (final p in [SetupProcess.bookings, SetupProcess.community, SetupProcess.purchases, SetupProcess.tax]) {
      expect(saved.levels[p], before[p], reason: p.name);
    }

    await _pump(tester, local, workspace);
    expect(_answer(tester, 'pay_online'), isTrue);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('setup-levels-apply')),
          )
          .onPressed,
      isNull,
      reason: 'reopened, nothing is left to apply',
    );
  });

  testWidgets('answers someone else saved meanwhile are shown, never '
      'overwritten', (tester) async {
    final local = FakeLocalSetupRepository();
    await local.saveSetupJourney(
      'ws-1',
      answers: const SetupAnswers({'association'}),
      levels: const {},
      expectedVersion: null,
      requestId: 'first',
    );
    await _pump(tester, local, FakeWorkspaceRepository.withWorkspace());
    expect(_answer(tester, 'association'), isTrue);

    // Another device saves while this one is answering.
    await local.saveSetupJourney(
      'ws-1',
      answers: const SetupAnswers({'books_places', 'approve_bookings'}),
      levels: const {},
      expectedVersion: 1,
      requestId: 'other-device',
    );
    await _tap(tester, 'setup-question-door_tablet');
    await _apply(tester);

    expect(
      find.text(
        'Someone else saved other answers meanwhile. Here they are: look '
        'again, then apply.',
      ),
      findsOneWidget,
    );
    final stored = (await local.setupJourney('ws-1'))!;
    expect(stored.version, 2);
    expect(stored.answers, const SetupAnswers({'books_places', 'approve_bookings'}));
    expect(_answer(tester, 'approve_bookings'), isTrue);
    expect(_answer(tester, 'door_tablet'), isFalse);
  });

  for (final (outcome, words) in [
    (SetupLevelsOutcome.journeyMoved, 'Someone else saved other answers meanwhile. Here they are: look again, then apply.'),
    (SetupLevelsOutcome.flagsMoved, 'The features changed meanwhile. Look again, then apply.'),
  ]) {
    testWidgets('#3713 -- on a server that writes the change whole, ${outcome.name} writes nothing and says so',
        (tester) async {
      final local = _Whole(outcome);
      final workspace = FakeWorkspaceRepository.withWorkspace();
      await _pump(tester, local, workspace);
      await _tap(tester, 'setup-question-issue_invoices');
      await _apply(tester);
      expect(local.calls, 1, reason: 'one change, sent once');
      expect(workspace.flagWrites, isEmpty, reason: 'no feature written behind it');
      expect(await local.setupJourney('ws-1'), isNull, reason: 'nor a journey');
      expect(find.text(words), findsOneWidget);
    });
  }

  testWidgets('beside the questions, what the law of the country asks, '
      'with its source and "ask your accountant" where unconfirmed', (
    tester,
  ) async {
    await _pump(
      tester,
      FakeLocalSetupRepository(),
      FakeWorkspaceRepository.withWorkspace(),
    );
    await _tap(tester, 'setup-choice-guidance');
    final card = find.byKey(const ValueKey('setup-obligations'));
    expect(card, findsOneWidget);
    expect(
      find.descendant(
        of: card,
        matching: find.text('What the law asks in Germany'),
      ),
      findsOneWidget,
    );
    // The bundled German rows: dated e-invoicing duties nobody confirmed,
    // and the confirmed small-business limits.
    expect(
      find.descendant(
        of: card,
        matching: find.textContaining(
          'Not confirmed for this country — ask your accountant.',
        ),
      ),
      findsWidgets,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.textContaining('The small-business VAT exemption'),
      ),
      findsNWidgets(2),
    );
    expect(
      find.descendant(of: card, matching: find.textContaining('Source: ')),
      findsWidgets,
    );
    expect(find.byKey(const ValueKey('setup-obligations-none')), findsNothing);
  });

  testWidgets('each level can be seen in the demo, at the screen that shows '
      'it; not from inside the demo', (tester) async {
    final opened = <Uri>[];
    await _pump(
      tester,
      FakeLocalSetupRepository(),
      FakeWorkspaceRepository.withWorkspace(),
      opened: opened,
    );
    await _tap(tester, 'setup-preset-complet');
    for (final p in SetupProcess.values) {
      final level = setupPresets[SetupPreset.complet]![p]!;
      final route = setupLevelDemoRoute(p, level);
      expect(
        find.byKey(ValueKey('setup-level-demo-${p.name}')),
        route == null ? findsNothing : findsOneWidget,
        reason: p.name,
      );
    }
    // #3235 — inside the app, after the visitor agreed; never a link out.
    await _tap(tester, 'setup-level-demo-bookings');
    expect(find.byKey(const Key('demo-entry-start')), findsOneWidget);
    expect(opened, isEmpty, reason: 'no URL leaves the app for the example');
    await tester.tap(find.byKey(const Key('demo-entry-start')));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SetupLevelsScreen)),
    );
    expect(container.read(demoEntryProvider), isTrue);
    final link = container.read(pendingDemoLinkProvider);
    expect(
      (link?.workspaceId, link?.persona, link?.to),
      ('ws-1', DemoPersona.owner, '/nfc-config'),
      reason: 'the demo starts at the screen that shows the level',
    );

    await _pump(
      tester,
      FakeLocalSetupRepository(),
      FakeWorkspaceRepository.withWorkspace(),
      opened: opened,
      inDemo: true,
    );
    expect(
      find.byKey(const ValueKey('setup-level-demo-bookings')),
      findsNothing,
    );
  });
}
