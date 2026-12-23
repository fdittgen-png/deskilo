// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A step of a wizard is one stop for a screen reader and one sentence: its name, its place and its state.
import 'package:deskilo/core/ui/wizard_progress.dart';
import 'package:deskilo/core/ui/wizard_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

/// The four steps of the walk.
const List<WizardStepSpec> _steps = [
  (name: 'name', label: 'Name'),
  (name: 'where', label: 'Where'),
  (name: 'start', label: 'Starting point'),
  (name: 'review', label: 'Review'),
];

/// Pumps the progress line on a desk, wide enough for all steps side by side.
Future<void> _pump(
  WidgetTester tester, {
  required List<WizardStepState> states,
  int index = 0,
  Locale locale = const Locale('en'),
  ValueChanged<int>? onStepTap,
}) async {
  await pumpApp(
    tester,
    Scaffold(
      body: WizardProgress(steps: _steps, states: states, index: index, onStepTap: onStepTap ?? (_) {}),
    ),
    locale: locale,
    size: const Size(1440, 900),
  );
}

/// Every node of the page that a screen reader stops at, in reading order.
List<SemanticsData> _spoken(WidgetTester tester) {
  final said = <SemanticsData>[];
  void walk(SemanticsNode node) {
    final data = node.getSemanticsData();
    if (data.label.isNotEmpty || data.value.isNotEmpty || data.hasAction(SemanticsAction.tap)) said.add(data);
    if (node.mergeAllDescendantsIntoThisNode) return;
    node.visitChildren((child) {
      walk(child);
      return true;
    });
  }

  walk(tester.getSemantics(find.byType(WizardProgress)));
  return said;
}

void main() {
  testWidgets('a step is one stop that says its name, its place and when it opens', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      states: const [
        WizardStepState.available,
        WizardStepState.unavailable,
        WizardStepState.unavailable,
        WizardStepState.unavailable,
      ],
    );

    final said = _spoken(tester);
    expect([for (final d in said) d.label], [
      'Name, step 1 of 4, open now',
      'Where, step 2 of 4, opens after step 1',
      'Starting point, step 3 of 4, opens after step 2',
      'Review, step 4 of 4, opens after step 3',
    ]);
    // The state is in the sentence; a second piece would be read apart from it.
    expect(said.every((d) => d.value.isEmpty), isTrue);
    expect(said.first.hasAction(SemanticsAction.tap), isTrue);
    expect(said.first.flagsCollection.isButton, isTrue);
    expect(said[1].hasAction(SemanticsAction.tap), isFalse, reason: 'a step that is closed cannot be opened');
    handle.dispose();
  });

  testWidgets('a step that is done, one that was skipped and the open one say so', (tester) async {
    final handle = tester.ensureSemantics();
    final tapped = <int>[];
    await _pump(
      tester,
      index: 2,
      states: const [
        WizardStepState.completed,
        WizardStepState.skipped,
        WizardStepState.available,
        WizardStepState.available,
      ],
      onStepTap: tapped.add,
    );

    expect([for (final d in _spoken(tester)) d.label], [
      'Name, step 1 of 4, completed',
      'Where, step 2 of 4, skipped, suggested settings',
      'Starting point, step 3 of 4, open now',
      'Review, step 4 of 4',
    ]);
    await tester.tap(find.byKey(const ValueKey('wizard-step-name')));
    expect(tapped, [0]);
    handle.dispose();
  });

  for (final (language, sentence) in const [
    ('de', 'Where, Schritt 2 von 4, öffnet sich nach Schritt 1'),
    ('fr', "Where, étape 2 sur 4, s'ouvre après l'étape 1"),
    ('es', 'Where, paso 2 de 4, se abre después del paso 1'),
    ('it', 'Where, passaggio 2 di 4, si apre dopo il passaggio 1'),
  ]) {
    testWidgets('a closed step says when it opens in $language', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        locale: Locale(language),
        states: const [
          WizardStepState.available,
          WizardStepState.unavailable,
          WizardStepState.unavailable,
          WizardStepState.unavailable,
        ],
      );
      expect(_spoken(tester)[1].label, sentence);
      handle.dispose();
    });
  }
}
