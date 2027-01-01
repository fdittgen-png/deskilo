// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup guide as one list: the first goal, the one or two steps before it
// and one counter, on a phone, a tablet and a wide window. Everything else
// waits, folded, under Later.
import 'dart:ui' show Tristate;

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/domain/setup_steps.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_providers.dart';

/// The server, which refuses what a person answers while [refuses] is set.
class _Server extends FakeLocalSetupRepository {
  _Server({super.status});
  bool refuses = false;

  /// Whether the app asked how long the steps took the instance, which nothing shows any more.
  bool askedForTimes = false;

  /// Older apps ask for the times; this one must not.
  Future<Map<String, ({int low, int high})>> stepTimingRanges() {
    askedForTimes = true;
    throw StateError('nobody shows the times');
  }

  @override
  Future<void> acknowledgeStep(String workspaceId, String step) =>
      refuses ? Future.error(StateError('refused')) : super.acknowledgeStep(workspaceId, step);
}

/// The three windows the guide is drawn for.
const _windows = [Size(390, 844), Size(768, 1024), Size(1440, 1000)];

Finder _key(String key) => find.byKey(ValueKey(key));

/// What the server answers for a business one second old: the steps in [set]
/// are done, those in [usual] hold the start values, the rest are missing.
/// [goal] is its first goal; an [older] server names neither.
SetupStatus _answer({
  Set<String> set = const {},
  Set<String> usual = const {'basics', 'hours', 'numbering', 'vat', 'approvals'},
  Set<String> off = const {'places', 'pricing', 'first_booking'},
  Map<String, Object> goal = const {
    'goal': 'invoice',
    'steps': ['legal_identity', 'payment_methods'],
    'reached': false,
  },
  Map<String, String> blocked = const {},
  bool older = false,
}) => SetupStatus.fromJson({
  'steps': [
    for (final s in setupSteps)
      {
        'step': s.id,
        'milestone': s.milestone.name,
        'required': s.required,
        'route': '/setup/step/${s.id}',
        'manual': s.evidence == 'manual',
        'state': off.contains(s.id)
            ? 'not_applicable'
            : set.contains(s.id) || usual.contains(s.id)
            ? 'ready'
            : blocked.containsKey(s.id)
            ? 'blocked'
            : 'needs_configuration',
        'blocked_by': [?blocked[s.id]],
        if (!older && !off.contains(s.id))
          'value': set.contains(s.id)
              ? 'set'
              : usual.contains(s.id)
              ? 'usual'
              : 'missing',
      },
  ],
  'milestones': const <Object>[],
  if (!older) 'first_goal': goal,
});

/// The goal of a coworking space with its prices at the usual values.
const _bookAPlace = {
  'goal': 'place_booking',
  'steps': ['places', 'pricing'],
  'reached': false,
};

GoRouter _router(WidgetTester tester) => GoRouter.of(tester.element(find.byType(Navigator).first));

/// Opens the guide of a business the server answers [status] for.
Future<_Server> _open(
  WidgetTester tester,
  SetupStatus status, {
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final server = _Server(status: status);
  await tester.pumpWidget(
    ProviderScope(overrides: standardTestOverrides(localSetup: server), child: const DeskiloApp()),
  );
  await tester.pumpAndSettle();
  _router(tester).go('/setup');
  await tester.pumpAndSettle();
  return server;
}

/// Brings the row or button [key] into the window and taps it.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

void main() {
  for (final size in _windows) {
    testWidgets('a service company sees two steps before Send your first invoice, at ${size.width.toInt()} px', (
      tester,
    ) async {
      await _open(tester, _answer(), size: size);
      expect(find.text('Send your first invoice'), findsOneWidget);
      expect(find.textContaining('of 2 done'), findsOneWidget);
      expect(find.text('0 of 2 done'), findsOneWidget);
      // a page of its own is called as the menu calls it; on a wide window the list is a pane with its own heading
      expect(find.text(size.width < 840 ? 'Configure workspace' : 'Setup guide'), findsOneWidget);
      // on a wide window the step's own page stands beside the card
      expect(_key('setup-guide-next-legal_identity'), size.width < 840 ? findsOneWidget : findsNothing);
      expect(_key('setup-step-payment_methods'), findsOneWidget);
      expect(find.textContaining('checked'), findsNothing);
      expect(find.textContaining('milestone'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Keep counts the usual values as done and the other step moves up', (tester) async {
    final server = await _open(tester, _answer(usual: {'basics', 'pricing'}, off: {}, goal: _bookAPlace, set: {'places'}));
    expect(find.text('1 of 2 done'), findsOneWidget);
    await _tap(tester, 'setup-step-keep-pricing');
    expect(server.stepCalls, ['ack:pricing']);
    expect(find.text('2 of 2 done'), findsOneWidget);
    expect(find.text('Everything is ready'), findsOneWidget);
    // taken back, it is the step to do again
    await _tap(tester, 'setup-step-undo-pricing');
    expect(find.text('1 of 2 done'), findsOneWidget);
    expect(_key('setup-step-keep-pricing'), findsOneWidget);
  });

  testWidgets('Keep turns 0 of 2 into 1 of 2 and the next step takes the card', (tester) async {
    await _open(
      tester,
      _answer(
        usual: {'pricing'},
        off: {},
        goal: {
          'goal': 'membership_fee',
          'steps': ['pricing', 'invite'],
          'reached': false,
        },
        blocked: {'invite': 'member_rights'},
      ),
    );
    expect(find.text('0 of 2 done'), findsOneWidget);
    expect(find.textContaining('Usual values: '), findsOneWidget);
    await _tap(tester, 'setup-step-keep-pricing');
    expect(find.text('1 of 2 done'), findsOneWidget);
    // the invitation waits for the rights, so the card is about the rights
    expect(_key('setup-guide-next-member_rights'), findsOneWidget);
    expect(_key('setup-guide-needed-for'), findsOneWidget);
  });

  testWidgets('a refused Keep says so and counts nothing', (tester) async {
    final server = await _open(tester, _answer(usual: {'pricing'}, off: {}, goal: _bookAPlace, set: {'places'}));
    server.refuses = true;
    await _tap(tester, 'setup-step-keep-pricing');
    expect(find.text('1 of 2 done'), findsOneWidget);
    expect(_key('setup-step-keep-pricing'), findsOneWidget);
    // and once the server takes it, the same button does it
    server.refuses = false;
    await tester.pumpAndSettle(const Duration(seconds: 5));
    await _tap(tester, 'setup-step-keep-pricing');
    expect(find.text('2 of 2 done'), findsOneWidget);
  });

  testWidgets('beside its own page the card of the next step has no button to open it and is the one chosen', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester, _answer(), size: _windows.last);
    expect(_key('setup-guide-next'), findsOneWidget);
    expect(_key('setup-guide-next-legal_identity'), findsNothing);
    expect(find.descendant(of: _key('setup-guide-next'), matching: find.byType(FilledButton)), findsNothing);
    expect(
      tester.getSemantics(_key('setup-guide-next')).getSemanticsData().flagsCollection.isSelected,
      Tristate.isTrue,
      reason: 'a screen reader hears that this step is the one open',
    );
    // with another step open beside the list, the card leads back to its own
    await _tap(tester, 'setup-step-payment_methods');
    expect(
      tester.getSemantics(_key('setup-guide-next')).getSemanticsData().flagsCollection.isSelected,
      isNot(Tristate.isTrue),
    );
    await _tap(tester, 'setup-guide-next-legal_identity');
    expect(_router(tester).state.uri.path, '/setup/step/legal_identity');
    expect(_key('setup-guide-next-legal_identity'), findsNothing);
    semantics.dispose();
  });

  testWidgets('usual values can be kept from the card while their page is open beside it', (tester) async {
    final server = await _open(
      tester,
      _answer(usual: {'pricing'}, off: {}, goal: _bookAPlace, set: {'places'}),
      size: _windows.last,
    );
    expect(_key('setup-guide-next-pricing'), findsNothing);
    await _tap(tester, 'setup-step-keep-pricing');
    expect(server.stepCalls, ['ack:pricing']);
  });

  testWidgets('the guide never asks how long the steps took', (tester) async {
    final server = await _open(tester, _answer());
    expect(find.text('0 of 2 done'), findsOneWidget);
    expect(server.askedForTimes, isFalse);
  });

  testWidgets('Later is closed and opens', (tester) async {
    await _open(tester, _answer());
    expect(_key('setup-guide-later'), findsOneWidget);
    expect(_key('setup-step-hours'), findsNothing);
    await _tap(tester, 'setup-guide-later');
    expect(_key('setup-step-hours'), findsOneWidget);
    expect(_key('setup-step-change-hours'), findsOneWidget);
  });

  testWidgets('with the goal reached the heading is gone and Later stands open', (tester) async {
    await _open(
      tester,
      _answer(
        set: {'legal_identity', 'payment_methods'},
        goal: {
          'goal': 'invoice',
          'steps': ['legal_identity', 'payment_methods'],
          'reached': true,
        },
      ),
    );
    expect(_key('setup-goal-title'), findsNothing);
    expect(_key('setup-goal-count'), findsNothing);
    expect(_key('setup-step-hours'), findsOneWidget);
    expect(_key('setup-guide-done'), findsOneWidget);
  });

  testWidgets('a server that names no values and no goal still gives a usable page', (tester) async {
    await _open(tester, _answer(older: true));
    expect(tester.takeException(), isNull);
    expect(_key('setup-guide-list'), findsOneWidget);
    expect(_key('setup-guide-later'), findsOneWidget);
    expect(_key('setup-guide-done'), findsOneWidget);
  });

  testWidgets('text at twice its size fits a phone', (tester) async {
    await _open(tester, _answer(), textScale: 2);
    await _tap(tester, 'setup-guide-later');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a screen reader meets each button of the list once', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester, _answer());
    final labels = <String>[];
    void walk(SemanticsNode node) {
      final data = node.getSemanticsData();
      if (data.flagsCollection.isButton && data.label.isNotEmpty) labels.add(data.label);
      node.visitChildren((child) {
        walk(child);
        return true;
      });
    }

    walk(tester.getSemantics(_key('setup-guide-list')));
    expect(labels, isNotEmpty);
    expect(labels.toSet(), hasLength(labels.length), reason: '$labels');
    semantics.dispose();
  });

  testWidgets("a step's page has its own title and says what it waits for", (tester) async {
    await _open(tester, _answer(blocked: {'online_payments': 'payment_methods'}));
    _router(tester).go('/setup/step/online_payments');
    await tester.pumpAndSettle();
    expect(find.textContaining('Waits for: '), findsOneWidget);
    expect(find.text('Configure workspace'), findsNothing);
    _router(tester).go('/setup/step/legal_identity');
    await tester.pumpAndSettle();
    expect(find.textContaining('Waits for: '), findsNothing);
  });

  testWidgets("Tab reaches the next step's button first", (tester) async {
    await _open(tester, _answer());
    final button = _key('setup-guide-next-legal_identity');
    final list = _key('setup-guide-list');
    // from anywhere before the list, the first stop inside it is the button
    for (var i = 0; i < 80; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final at = FocusManager.instance.primaryFocus!.context!;
      final inList = find.descendant(of: list, matching: find.byElementPredicate((e) => e == at)).evaluate().isNotEmpty;
      if (!inList) continue;
      expect(
        find.descendant(of: button, matching: find.byElementPredicate((e) => e == at)).evaluate(),
        isNotEmpty,
      );
      return;
    }
    fail('Tab never reached the list');
  });
}
