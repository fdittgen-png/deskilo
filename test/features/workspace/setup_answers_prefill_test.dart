// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3076 — the questions open from what the space already does: a switch is
// on where the current levels say so, before the owner touches anything,
// and nothing is planned until an answer changes. "Not sure yet" is a third
// answer: it keeps the safe level and says which processes stay there.
import 'package:deskilo/features/workspace/domain/setup_level_change.dart';
import 'package:deskilo/features/workspace/domain/setup_levels.dart';
import 'package:deskilo/features/workspace/domain/setup_opening.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/screens/setup_levels_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The feature flags of a space that does [vector] (the rest at the
/// defaults).
Map<String, dynamic> _flagsFor(SetupLevelVector vector) {
  final stored = resolveEnabledFeatures(const {});
  final current = currentSetupLevels(stored);
  return planSetupLevels(
    stored: stored,
    current: current,
    chosen: {...current, ...vector},
  ).flags;
}

Future<void> _pump(WidgetTester tester, Map<String, dynamic> flags) async {
  tester.view.physicalSize = const Size(900, 9000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpApp(
    tester,
    const SetupLevelsScreen(),
    overrides: standardTestOverrides(
      workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: flags),
    ),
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

bool _on(WidgetTester tester, String question) => tester
    .widget<SwitchListTile>(find.byKey(ValueKey('setup-question-$question')))
    .value;

void main() {
  // #3286 — the same chip repeated per question has a name per question.
  testWidgets('each Not sure yet chip is named after its question', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, _flagsFor({SetupProcess.payments: 'online'}));
    String label(String q) => tester
        .getSemantics(find.byKey(ValueKey('setup-question-$q-unknown')))
        .label;
    final a = label('pay_online');
    final b = label('door_tablet');
    expect(a, startsWith('Not sure yet: '));
    expect(b, startsWith('Not sure yet: '));
    expect(a, isNot(b));
    handle.dispose();
  });

  testWidgets('uncertainty never downgrades an existing yes to no', (
    tester,
  ) async {
    await _pump(tester, _flagsFor({SetupProcess.payments: 'online'}));
    expect(_on(tester, 'pay_online'), isTrue);
    await tester.tap(
      find.byKey(const ValueKey('setup-question-pay_online-unknown')),
    );
    await tester.pumpAndSettle();
    expect(_on(tester, 'pay_online'), isTrue);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('setup-levels-apply')),
          )
          .onPressed,
      isNull,
    );
  });

  test('the questions open with what the features say, half a level included', () {
    final opening = setupOpeningOf(
      saved: null,
      stored: {
        WorkspaceFeature.invoicing,
        WorkspaceFeature.placeBooking,
        WorkspaceFeature.meetingRooms,
        WorkspaceFeature.customRoles,
      },
      kinds: null,
    );
    expect(opening.answers, const SetupAnswers({'issue_invoices', 'books_places', 'several_rooms_or_sites', 'organised'}));
  });

  testWidgets('a business that sends invoices with half of the level on opens with yes, and nothing to apply', (
    tester,
  ) async {
    final flags = {'moneyTab': true, 'invoicing': true};
    expect(
      currentSetupLevels(resolveEnabledFeatures(flags))[SetupProcess.money],
      isNot('invoices'),
      reason: 'the level itself is not reached',
    );
    await _pump(tester, flags);
    expect(_on(tester, 'issue_invoices'), isTrue);
    expect(find.text('Nothing changes: your business already does this.'), findsOneWidget);
    // no and yes again says what the page opened with: still nothing to change
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const ValueKey('setup-question-issue_invoices')));
      await tester.pumpAndSettle();
    }
    expect(_on(tester, 'issue_invoices'), isTrue);
    expect(find.text('Nothing changes: your business already does this.'), findsOneWidget);
  });

  testWidgets('a configured space opens with its questions answered', (
    tester,
  ) async {
    await _pump(
      tester,
      _flagsFor({
        SetupProcess.money: 'invoices',
        SetupProcess.tax: 'vat',
        SetupProcess.bookings: 'resources',
      }),
    );
    expect(_on(tester, 'issue_invoices'), isTrue);
    expect(_on(tester, 'vat_registered'), isFalse, reason: 'a feature is no registration: only the regime says it');
    expect(_on(tester, 'several_rooms_or_sites'), isTrue);
    expect(_on(tester, 'keep_books'), isFalse);
    expect(_on(tester, 'pay_online'), isFalse);
    // Nothing is asked to change before an answer does.
    expect(
      find.text('Nothing changes: your business already does this.'),
      findsOneWidget,
    );
  });

  testWidgets('"not sure yet" preserves the answer and prevents applying', (
    tester,
  ) async {
    await _pump(tester, const {});
    await tester.tap(
      find.byKey(const ValueKey('setup-question-pay_online-unknown')),
    );
    await tester.pumpAndSettle();
    expect(_on(tester, 'pay_online'), isFalse);
    final note = tester.widget<Text>(
      find.byKey(const ValueKey('setup-question-pay_online-note')),
    );
    expect(note.data, contains('previous choice is kept'));
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('setup-levels-apply')),
          )
          .onPressed,
      isNull,
    );
    // Answering for real replaces the note.
    await tester.tap(find.byKey(const ValueKey('setup-question-pay_online')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('setup-question-pay_online-note')),
      findsNothing,
    );
  });
}
