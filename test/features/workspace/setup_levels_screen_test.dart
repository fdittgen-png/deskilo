// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 — the levels screen: nothing changes before the owner answers; an
// answer sets each process's level with its reason and applying writes
// exactly the planned change; switching anything off asks first, and a
// "no" writes nothing.
import 'dart:async';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/workspace/domain/setup_journey.dart';
import 'package:deskilo/features/workspace/domain/setup_level_change.dart';
import 'package:deskilo/features/workspace/domain/setup_levels.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/feature_copy.dart';
import 'package:deskilo/features/workspace/presentation/feature_names.dart';
import 'package:deskilo/features/workspace/presentation/screens/setup_levels_screen.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// Answers saved earlier by a person whose name is [by].
class _SavedBy extends FakeLocalSetupRepository {
  _SavedBy(this.by);

  final String by;

  @override
  Future<SetupJourney?> setupJourney(String workspaceId) async =>
      SetupJourney(answers: const SetupAnswers(), levels: const {}, version: 1, updatedByName: by);
}

/// Opens the page with its questions and levels unfolded, over a workspace whose stored switches are [flags].
Future<FakeWorkspaceRepository> _pump(WidgetTester tester, {Map<String, bool> flags = const {}}) async {
  tester.view.physicalSize = const Size(900, 9000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = FakeWorkspaceRepository.withWorkspace(featureFlags: flags);
  await pumpApp(
    tester,
    const SetupLevelsScreen(),
    overrides: standardTestOverrides(workspace: repo),
  );
  await tester.pumpAndSettle();
  for (final (key, child) in [
    ('setup-questions-money', 'setup-question-issue_invoices'),
    ('setup-questions-operations', 'setup-question-keep_books'),
    ('setup-choices-advanced', 'setup-level-bookings'),
  ]) {
    if (find.byKey(ValueKey(child)).evaluate().isEmpty) {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
  }
  return repo;
}

/// What the page is to plan for the quick start [preset] in the workspace of [repo].
SetupLevelChange _planFor(FakeWorkspaceRepository repo, SetupPreset preset) {
  final stored = resolveEnabledFeatures(repo.workspaces.first.featureFlags);
  // #3300 — the screen plans for the space's country.
  final country = repo.workspaces.first.countryCode;
  final current = currentSetupLevels(stored, country: country);
  final start = setupQuickStart(preset, booksPlaces: stored.contains(WorkspaceFeature.placeBooking));
  return planSetupLevels(
    stored: stored,
    current: current,
    chosen: {...current, ...start.levels},
    country: country,
    additions: {for (final id in start.additions) id: true},
  );
}

void main() {
  testWidgets('answering a question preserves deliberate levels until reset', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('setup-preset-complet')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final before = tester
        .widget<AppCompactDropdown<String>>(
          find.byKey(const ValueKey('setup-level-bookings')),
        )
        .value;
    await tester.tap(
      find.byKey(const ValueKey('setup-question-approve_bookings')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester
          .widget<AppCompactDropdown<String>>(
            find.byKey(const ValueKey('setup-level-bookings')),
          )
          .value,
      before,
    );
    expect(find.byKey(const ValueKey('setup-choices-reset')), findsOneWidget);
  });

  testWidgets('who saved last is named, and without a name the line is left out', (tester) async {
    for (final by in ['Ada', ' ']) {
      await pumpApp(
        tester,
        SetupLevelsScreen(key: ValueKey(by)),
        overrides: standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), localSetup: _SavedBy(by)),
      );
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.textContaining('Last saved by'), by == 'Ada' ? findsOneWidget : findsNothing);
    }
  });

  testWidgets('before an answer, nothing changes', (tester) async {
    await _pump(tester);
    expect(
      find.text('Nothing changes: your business already does this.'),
      findsOneWidget,
    );
    final apply = tester.widget<FilledButton>(
      find.byKey(const ValueKey('setup-levels-apply')),
    );
    expect(apply.onPressed, isNull);
  });

  testWidgets('a quick start writes exactly the planned change', (
    tester,
  ) async {
    final repo = await _pump(tester);
    final expected = _planFor(repo, SetupPreset.complet);
    expect(expected.isEmpty, isFalse, reason: 'the fixture must move');
    await tester.tap(find.byKey(const ValueKey('setup-preset-complet')));
    await tester.pumpAndSettle();
    await _unfoldDetails(tester);
    expect(find.byKey(const ValueKey('setup-levels-on')), findsOneWidget);
    // #2871: the preview names the guide's steps that set those features up.
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('setup-levels-steps')))
          .data,
      startsWith('Then set them up in the guide: '),
    );
    await tester.tap(find.byKey(const ValueKey('setup-levels-apply')));
    await tester.pumpAndSettle();
    if (expected.switchOff.isNotEmpty) {
      await tester.tap(
        find.byKey(const ValueKey('setup-levels-confirm-off-yes')),
      );
      await tester.pumpAndSettle();
    }
    expect(repo.flagWrites, [expected.flags]);
  });

  testWidgets('a quick start leaves a business without places without them', (tester) async {
    final repo = await _pump(tester, flags: const {'placeBooking': false, 'kioskMode': false, 'carnets': false});
    final expected = _planFor(repo, SetupPreset.complet);
    await tester.tap(find.byKey(const ValueKey('setup-preset-complet')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester.widget<AppCompactDropdown<String>>(find.byKey(const ValueKey('setup-level-bookings'))).value,
      'none',
    );
    bool isOn(String addition) =>
        tester.widget<SwitchListTile>(find.byKey(ValueKey('setup-addition-$addition'))).value;
    expect(isOn('door_tablet'), isFalse);
    expect(isOn('carnets'), isFalse);
    expect(isOn('member_invoices'), isTrue);
    await tester.tap(find.byKey(const ValueKey('setup-levels-apply')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    if (expected.switchOff.isNotEmpty) {
      await tester.tap(find.byKey(const ValueKey('setup-levels-confirm-off-yes')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(repo.flagWrites, [expected.flags]);
    for (final key in ['placeBooking', 'kioskMode', 'carnets', 'sessions']) {
      expect(repo.flagWrites.single, isNot(containsPair(key, true)), reason: key);
    }
  });

  testWidgets('the preview speaks in what the space gets, never switch names', (
    tester,
  ) async {
    final repo = await _pump(tester);
    final expected = _planFor(repo, SetupPreset.complet);
    await tester.tap(find.byKey(const ValueKey('setup-preset-complet')));
    await tester.pumpAndSettle();
    // #3283 — folded until asked for.
    expect(find.byKey(const ValueKey('setup-levels-on')), findsNothing);
    await _unfoldDetails(tester);
    final l10n = AppLocalizationsEn();
    // #3283 — each switch: its Features-screen title, its description below.
    for (final f in expected.switchOn) {
      final row = find.byKey(ValueKey('setup-levels-switch-${f.name}'));
      expect(row, findsOneWidget, reason: f.name);
      final texts = tester
          .widgetList<Text>(
            find.descendant(of: row, matching: find.byType(Text)),
          )
          .map((t) => t.data)
          .toList();
      expect(texts, [featureName(l10n, f), featureDescription(l10n, f)]);
    }
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('setup-levels-on'))).data,
      'Your business gets:',
    );
    // the app has no page for it yet, so the level neither names nor switches it on
    expect(expected.switchOn, isNot(contains(WorkspaceFeature.guestParticipation)));
    expect(find.byKey(const ValueKey('setup-levels-switch-guestParticipation')), findsNothing);
  });

  testWidgets('switching off asks first, and a no writes nothing', (
    tester,
  ) async {
    final repo = await _pump(tester);
    final expected = _planFor(repo, SetupPreset.essentiel);
    expect(expected.switchOff, isNotEmpty, reason: 'the fixture must lower');
    await tester.tap(find.byKey(const ValueKey('setup-preset-essentiel')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('setup-levels-apply')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('setup-levels-confirm-off')),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.flagWrites, isEmpty);
  });

  testWidgets('an answer gives its process a level and says why', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('setup-question-keep_books')));
    await tester.pumpAndSettle();
    expect(find.text('Because you keep accounting books'), findsOneWidget);
  });

  // #3283 — a save that cannot land says why and writes nothing; Apply
  // stays to try again, and a retry writes the planned change once.
  Future<void> apply(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('setup-levels-apply')));
    await _frames(tester);
    final yes = find.byKey(const ValueKey('setup-levels-confirm-off-yes'));
    if (yes.evaluate().isNotEmpty) {
      await tester.tap(yes);
      await _frames(tester);
    }
  }

  testWidgets('a conflicting save writes nothing and says so', (tester) async {
    final repo = await _pump(tester);
    repo.flagConflictNext = true;
    await tester.tap(find.byKey(const ValueKey('setup-preset-complet')));
    await _frames(tester);
    await apply(tester);
    expect(repo.flagWrites, isEmpty);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('a right withdrawn meanwhile: refused, nothing written', (
    tester,
  ) async {
    final repo = await _pump(tester);
    repo.flagWriteErrorNext = const PostgrestException(
      message: 'permission denied',
      code: PgCode.insufficientPrivilege,
    );
    await tester.tap(find.byKey(const ValueKey('setup-preset-complet')));
    await _frames(tester);
    await apply(tester);
    expect(repo.flagWrites, isEmpty);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('Workspace saved.'), findsNothing);
  });

  testWidgets('a failed save says so; Try again writes the change once', (
    tester,
  ) async {
    final repo = await _pump(tester);
    final expected = _planFor(repo, SetupPreset.complet);
    repo.flagWriteErrorNext = TimeoutException('offline');
    await tester.tap(find.byKey(const ValueKey('setup-preset-complet')));
    await _frames(tester);
    await apply(tester);
    expect(repo.flagWrites, isEmpty);
    expect(
      find.text('The choices could not be saved. Try again.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 6)); // the notice leaves
    await _frames(tester);
    await apply(tester);
    expect(repo.flagWrites, [expected.flags]);
  });

  testWidgets('each question carries a business example', (tester) async {
    await _pump(tester);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('setup-question-issue_invoices')),
        matching: find.textContaining('numbered invoice'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the summary counts the open answers and takes the focus to '
      'the first, unfolding its group', (tester) async {
    await _pump(tester);
    expect(find.byKey(const ValueKey('form-error-summary-go')), findsNothing);
    await tester.tap(
      find.byKey(const ValueKey('setup-question-door_tablet-unknown')),
    );
    await _frames(tester);
    await tester.tap(find.byKey(const ValueKey('form-error-summary-go')));
    await _frames(tester);
    final question = find.byKey(const ValueKey('setup-question-door_tablet'));
    expect(question, findsOneWidget);
    final focused = FocusManager.instance.primaryFocus?.context;
    expect(
      focused != null &&
          find
              .ancestor(
                of: find.byElementPredicate((e) => e == focused),
                matching: question,
              )
              .evaluate()
              .isNotEmpty,
      isTrue,
      reason: 'the focus is on the first open question',
    );
  });
}

/// #3283 — the exact switches are behind the review's disclosure.
Future<void> _unfoldDetails(WidgetTester tester) async {
  final details = find.byKey(const ValueKey('setup-levels-details'));
  await tester.ensureVisible(details);
  await tester.tap(details);
  await _frames(tester);
}

/// A few frames and the half second an expansion or a notice takes.
Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}
