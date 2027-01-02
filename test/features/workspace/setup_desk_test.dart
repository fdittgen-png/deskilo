// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup guide on a wide window: its list beside the page the address
// names, and the phone's pages as before. A step's draft is its
// own: leaving a step whose answers are a draft asks first by every way out
// — the steps beside it, Next and Back by the keys, Escape and the
// browser's history — and the draft read afterwards is the step's own.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/core/demo/seed/demo_setup_status.dart';
import 'package:deskilo/core/ui/app_durations.dart';
import 'package:deskilo/features/workspace/domain/setup_guide_plan.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/presentation/screens/setup_step_screen.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setup_desk.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/dictionary_labels.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_providers.dart';

const _workspace = 'ws-1';

/// The Demo's rules over the catalogue, the space's look switched on: the
/// basics and the hours done.
final SetupStatus _status = demoSetupStatus(
  const {'workspaceBranding': true},
  ready: {'basics', 'hours'},
);

/// A business with only its look left to do: the guide's own address shows it.
const _onlyLook = SetupStatus(
  steps: [
    SetupStepStatus(
      step: 'look',
      milestone: 'bookable',
      required: false,
      state: SetupStepState.needsConfiguration,
      route: '/setup/step/look',
    ),
  ],
);

/// A business with only its services left to do, a step without a page in the guide.
const _onlyServices = SetupStatus(
  steps: [
    SetupStepStatus(
      step: 'session_services',
      milestone: 'bookable',
      required: true,
      state: SetupStepState.needsConfiguration,
      route: '/services',
    ),
  ],
);

final _returnBar = find.byKey(const ValueKey('setup-return-bar'));
final _steps = find.byKey(const ValueKey('setup-desk-steps'));
final _keep = find.byKey(const ValueKey('wizard-keep-draft'));
final _leave = find.byKey(const ValueKey('wizard-discard-draft'));

Future<FakeLocalSetupRepository> _pump(
  WidgetTester tester, {
  required Size size,
  String at = '/setup',
  SetupStatus? status,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final server = FakeLocalSetupRepository(status: status ?? _status);
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(localSetup: server),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await _go(tester, at);
  return server;
}

GoRouter _router(WidgetTester tester) =>
    GoRouter.of(tester.element(find.byType(Navigator).first));

/// Does [act] and lets the page or the question it opens settle.
Future<void> _then(WidgetTester tester, FutureOr<void> Function() act) async {
  await act();
  await tester.pumpAndSettle();
}

/// Goes to [path], as an entry of the menu does.
Future<void> _go(WidgetTester tester, String path) => _then(tester, () => _router(tester).go(path));

/// Taps [target].
Future<void> _press(WidgetTester tester, Finder target) => _then(tester, () => tester.tap(target));

String _at(WidgetTester tester) => _router(tester).state.uri.path;

AppLocalizations get _l10n => lookupAppLocalizations(const Locale('en'));

/// Types a colour into the look step and waits for its draft to be saved.
Future<void> _typeDraft(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(const ValueKey('setup-look-hex')),
    '#123456',
  );
  await tester.pump(AppDurations.draftAutosave);
  await tester.pumpAndSettle();
}

/// Puts the keyboard's focus on the steps beside the page.
void _focusSteps(WidgetTester tester) =>
    Focus.of(tester.element(find.text(_l10n.setupStepTitle('hours')).first))
        .requestFocus();

Future<void> _keys(WidgetTester tester, List<LogicalKeyboardKey> keys) async {
  for (final k in keys) {
    await tester.sendKeyDownEvent(k);
  }
  for (final k in keys.reversed) {
    await tester.sendKeyUpEvent(k);
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('on a wide window the list stands beside the page of the step to '
      'do now, under the guide\'s one title', (tester) async {
    await _pump(tester, size: const Size(1440, 1000));
    expect(_steps, findsOneWidget);
    expect(tester.getSize(_steps).width, 320);
    expect(find.text(_l10n.setupGuideTitle), findsOneWidget);
    final next = SetupGuidePlan.of(_status).beside!.step;
    expect(_at(tester), '/setup');
    expect(tester.widget<SetupStepScreen>(find.byType(SetupStepScreen)).stepId, next);
    expect(tester.takeException(), isNull);
  });

  testWidgets('from 840 px the list keeps its width beside the page', (tester) async {
    await _pump(tester, size: const Size(1024, 800), at: '/setup/step/look');
    expect(tester.getSize(_steps).width, 320);
    expect(find.byKey(const ValueKey('setup-look-hex')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a step the guide opens over itself (a push) is drawn beside '
      'the steps, and Back returns to the guide', (tester) async {
    await _pump(tester, size: const Size(1440, 1000));
    unawaited(_router(tester).push('/setup/step/look'));
    await tester.pumpAndSettle();
    expect(_at(tester), '/setup/step/look');
    expect(_steps, findsOneWidget);
    expect(find.byKey(const ValueKey('setup-look-hex')), findsOneWidget);

    _router(tester).pop();
    await tester.pumpAndSettle();
    expect(_at(tester), '/setup');
    expect(find.byKey(const ValueKey('setup-look-hex')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // The guide's own address draws the step to do now; a step's address is one entry above it. Leaving either for the
  // screen of the step keeps the guide under that screen, and its status is read again on the way back.
  for (final from in ['/setup', '/setup/step/session_services']) {
    testWidgets('a step done on a screen of its own, opened from $from, leads back to the guide', (tester) async {
      final server = await _pump(tester, size: const Size(1440, 1000), at: from, status: _onlyServices);
      expect(_returnBar, findsNothing, reason: 'the list beside the page is the way back');
      await _press(tester, find.text(_l10n.setupStepOpenScreen));
      expect(_at(tester), '/services');
      expect(_returnBar, findsOneWidget);

      final before = server.statusReads;
      await _then(tester, () => _router(tester).pop());
      expect(_at(tester), '/setup');
      expect(_steps, findsOneWidget);
      expect(_returnBar, findsNothing);
      expect(server.statusReads, greaterThan(before), reason: 'the step may be done now');

      await _press(tester, find.text(_l10n.setupStepOpenScreen));
      await _press(tester, find.byKey(const ValueKey('setup-return')));
      expect(_at(tester), '/setup');
      expect(_steps, findsOneWidget);
      expect(_returnBar, findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the menu asks once before it leaves a step with a draft, on the guide\'s own address and on the step\'s', (
    tester,
  ) async {
    await _pump(tester, size: const Size(1440, 1000), status: _onlyLook);
    for (final at in ['/setup', '/setup/step/look']) {
      await _go(tester, at);
      await _typeDraft(tester);
      await _go(tester, '/members');
      expect(_keep, findsOneWidget, reason: 'leaving $at asks');
      await _press(tester, _keep);
      expect(_at(tester), at);
      expect(find.text('#123456'), findsOneWidget);
      await _go(tester, '/members');
      await _press(tester, _leave);
      expect(_leave, findsNothing, reason: 'asked once');
      expect(_at(tester), '/members');
    }
    // without a draft it asks nothing
    await _go(tester, '/setup/step/hours');
    await _go(tester, '/members');
    expect(_at(tester), '/members');
  });

  testWidgets('a step left clean for the guide\'s own address still asks for what is typed there afterwards', (
    tester,
  ) async {
    await _pump(tester, size: const Size(1440, 1000), status: _onlyLook, at: '/setup/step/look');
    await _go(tester, '/setup');
    await _typeDraft(tester);
    await _go(tester, '/members');
    expect(_keep, findsOneWidget);
  });

  testWidgets('a phone keeps the guide as its own page', (tester) async {
    await _pump(tester, size: const Size(390, 844));
    expect(_steps, findsNothing);
    expect(find.byKey(const ValueKey('setup-guide-list')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every way out of a step with a draft asks first, and the '
      'draft written is that step\'s own', (tester) async {
    final server = await _pump(
      tester,
      size: const Size(1440, 1000),
      at: '/setup/step/look',
    );
    final order = setupDeskSequence(_status);
    final look = order.indexOf('step/look');
    expect(look, greaterThan(0), reason: 'the look step is listed');
    await _typeDraft(tester);

    // The steps beside it: Stay keeps the step; Leave opens the other.
    await tester.ensureVisible(find.byKey(const ValueKey('setup-guide-done')));
    await tester.tap(find.byKey(const ValueKey('setup-guide-done')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // the card with the choice of the first goal stands above the steps
    await tester.ensureVisible(find.byKey(const ValueKey('setup-step-hours')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('setup-step-hours')));
    await tester.pumpAndSettle();
    expect(_keep, findsOneWidget);
    await tester.tap(_keep);
    await tester.pumpAndSettle();
    expect(_at(tester), '/setup/step/look');
    await tester.tap(find.byKey(const ValueKey('setup-step-hours')));
    await tester.pumpAndSettle();
    await tester.tap(_leave);
    await tester.pumpAndSettle();
    expect(_at(tester), '/setup/step/hours');
    expect((await server.stepDraft(_workspace, 'look'))?.payload, isNotNull);
    expect(await server.stepDraft(_workspace, 'hours'), isNull);

    // The browser's Back: a step without a draft is left at once, and the
    // draft is back on the step it belongs to.
    await _router(tester).routeInformationProvider.didPushRouteInformation(
      RouteInformation(uri: Uri.parse('/setup/step/look')),
    );
    await tester.pumpAndSettle();
    expect(_at(tester), '/setup/step/look');
    expect(find.text('#123456'), findsOneWidget);

    // Alt+←: the step before, after the question.
    _focusSteps(tester);
    await _keys(tester, [
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.arrowLeft,
    ]);
    expect(_leave, findsOneWidget);
    await tester.tap(_leave);
    await tester.pumpAndSettle();
    expect(_at(tester), '/setup/${order[look - 1]}');

    // Ctrl+Enter: the next one, after the question.
    _router(tester).go('/setup/step/look');
    await tester.pumpAndSettle();
    _focusSteps(tester);
    await _keys(tester, [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.enter,
    ]);
    expect(_leave, findsOneWidget);
    await tester.tap(_leave);
    await tester.pumpAndSettle();
    expect(_at(tester), '/setup/${order[look + 1]}');

    // Escape on the step: back to the guide, after the question.
    _router(tester).go('/setup/step/look');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('setup-look-hex')));
    await tester.pumpAndSettle();
    await _keys(tester, [LogicalKeyboardKey.escape]);
    expect(_leave, findsOneWidget);
    await tester.tap(_leave);
    await tester.pumpAndSettle();
    expect(_at(tester), '/setup');

    expect(await server.stepDraft(_workspace, 'look'), isNotNull);
    for (final other in order.where((a) => a.startsWith('step/'))) {
      final id = other.substring('step/'.length);
      if (id == 'look') continue;
      expect(await server.stepDraft(_workspace, id), isNull, reason: id);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a step saved beside the list changes its row without a tap on it', (tester) async {
    SetupStatus approvals(SetupStepValue value) => SetupStatus(
      steps: [
        SetupStepStatus(
          step: 'approvals',
          milestone: 'bookable',
          required: false,
          state: SetupStepState.ready,
          value: value,
          route: '/setup/step/approvals',
        ),
      ],
    );
    final server = await _pump(
      tester,
      size: const Size(1440, 1000),
      at: '/setup/step/approvals',
      status: approvals(SetupStepValue.usual),
    );
    final list = find.byKey(const ValueKey('setup-desk-steps'));
    Finder line(String text) => find.descendant(of: list, matching: find.text(text));
    expect(line('Usual values: no approvals'), findsOneWidget);

    // the server calls the step settled from now on; the page's own save makes the list ask
    server.status = approvals(SetupStepValue.set);
    await _press(tester, find.byKey(const ValueKey('setup-approvals-apply')));
    expect(line('Done (1)'), findsOneWidget);
    expect(line('Usual values'), findsNothing);
  });
}
