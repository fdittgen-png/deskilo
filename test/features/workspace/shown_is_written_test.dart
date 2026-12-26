// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Nothing is written that is not shown: every function a level, an addition or the start of a business switches is one
// the owner reads in the preview and finds among the switches afterwards. Held over the whole table of levels, so a
// function the app does not offer yet cannot come on through it.
import 'package:deskilo/core/demo/data/business_kind_profiles.g.dart';
import 'package:deskilo/features/workspace/domain/business_kind.dart';
import 'package:deskilo/features/workspace/domain/business_start_draft.dart';
import 'package:deskilo/features/workspace/domain/business_start_plan.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/setup_level_change.dart';
import 'package:deskilo/features/workspace/domain/setup_levels.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_process.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setup_level_preview.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _guests = WorkspaceFeature.guestParticipation;

/// The businesses a level is chosen in: a new one, one with everything off, one with everything on.
final _starts = {
  'new': resolveEnabledFeatures(defaultFeatureFlagsForNewWorkspace()),
  'all off': <WorkspaceFeature>{},
  'all on': WorkspaceFeature.values.toSet(),
};

/// Every single choice of the page of levels in a business in [country] that stores [stored]: each level of each process,
/// each addition switched on and off, and each quick start.
Iterable<(String, SetupLevelChange)> _choices(Set<WorkspaceFeature> stored, String country) sync* {
  final now = currentSetupLevels(stored, country: country);
  SetupLevelChange plan(SetupLevelVector levels, [Map<String, bool> additions = const {}]) => planSetupLevels(
    stored: stored,
    current: now,
    chosen: {...now, ...levels},
    country: country,
    additions: additions,
  );
  for (final MapEntry(key: process, value: levels) in setupLevels.entries) {
    for (final level in levels) {
      yield ('${process.name} ${level.id}', plan({process: level.id}));
    }
  }
  for (final a in setupAdditions) {
    for (final want in [true, false]) {
      yield ('${a.id} $want', plan(const {}, {a.id: want}));
    }
  }
  for (final preset in SetupPreset.values) {
    final start = setupQuickStart(preset, booksPlaces: stored.contains(WorkspaceFeature.placeBooking));
    yield (preset.name, plan(start.levels, {for (final a in start.additions) a: true}));
  }
}

void main() {
  test('every function a choice switches is among the switches of the business afterwards', () {
    for (final country in ['DE', 'FR', 'GB', 'CH']) {
      for (final MapEntry(key: start, value: stored) in _starts.entries) {
        for (final (choice, change) in _choices(stored, country)) {
          final reason = '$country, $start: $choice';
          final hidden = notSelectableIn(country, stored);
          expect([for (final f in change.switchOn) if (hidden.containsKey(f)) f.name], isEmpty, reason: reason);
          expect([for (final f in change.switchOff) if (hidden.containsKey(f)) f.name], isEmpty, reason: reason);
          final named = {for (final f in [...change.switchOn, ...change.switchOff]) f.dbKey};
          expect(change.flags.keys.toSet(), named, reason: reason);
          expect(change.expected.keys.toSet(), named, reason: reason);
        }
      }
    }
  });

  testWidgets('the preview names every function a choice switches, and counts them all', (tester) async {
    for (final MapEntry(key: start, value: stored) in _starts.entries) {
      for (final (choice, change) in _choices(stored, 'DE')) {
        if (change.isEmpty) continue;
        final reason = '$start: $choice';
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(reason),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: SingleChildScrollView(child: SetupLevelPreview(change: change))),
          ),
        );
        await tester.pumpAndSettle();
        final l10n = AppLocalizations.of(tester.element(find.byType(SetupLevelPreview)))!;
        expect(find.text(l10n.setupChoicesSummary(change.flags.length)), findsOneWidget, reason: reason);
        await tester.tap(find.byKey(const ValueKey('setup-levels-details')));
        await tester.pumpAndSettle();
        final byKey = WorkspaceFeature.values.asNameMap();
        expect(
          [
            for (final key in change.flags.keys)
              // a function that waits for another is named above the list, with what it waits for
              if (find.byKey(ValueKey('setup-levels-switch-${byKey[key]?.name}')).evaluate().isEmpty &&
                  find.byKey(ValueKey('setup-levels-waits-${byKey[key]?.name}')).evaluate().isEmpty)
                key,
          ],
          isEmpty,
          reason: reason,
        );
      }
    }
  });

  test('bookings at "resources" do not switch guest visits on, and the business stands there without them', () {
    final before = _starts['new']!;
    final now = currentSetupLevels(before);
    final change = planSetupLevels(
      stored: before,
      current: now,
      chosen: {...now, SetupProcess.bookings: 'resources'},
    );
    expect(change.switchOn, contains(WorkspaceFeature.meetingRooms));
    expect(change.flags, isNot(contains(_guests.dbKey)));
    expect(change.expected, isNot(contains(_guests.dbKey)));
    final after = {...before, ...change.switchOn};
    expect(currentSetupLevels(after)[SetupProcess.bookings], 'resources');
  });

  test('a business that stores guest visits on and chooses a lower level is told that they go off', () {
    final stored = {..._starts['new']!, ...setupFeatureDelta({SetupProcess.bookings: 'resources'}).on, _guests};
    final now = currentSetupLevels(stored);
    expect(now[SetupProcess.bookings], 'resources');
    final change = planSetupLevels(
      stored: stored,
      current: now,
      chosen: {...now, SetupProcess.bookings: 'simple'},
    );
    expect(change.switchOff, contains(_guests));
    expect(change.flags, containsPair(_guests.dbKey, false));
    expect(change.expected, containsPair(_guests.dbKey, true));
  });

  test('no kind of business starts with a function that is not among the switches', () {
    final kinds = [
      for (final (i, e) in businessKindProfiles.entries.indexed) BusinessKind(code: e.key, sortOrder: i, profile: e.value),
    ];
    for (final kind in KnownBusinessKind.values) {
      final usual = BusinessStartDraft(kind: kind);
      final drafts = [
        usual,
        for (final q in setupQuestionTable)
          for (final yes in [true, false]) usual.withAnswer(q.id, yes: yes),
        // every question answered yes: the highest level each process reaches
        setupQuestionTable.fold(usual, (d, q) => d.withAnswer(q.id, yes: true)),
      ];
      for (final draft in drafts) {
        final flags = planBusinessStart(
          draft,
          place: (country: 'DE', hasVat: true),
          kinds: kinds,
          rates: const [],
        ).start.flags;
        final on = {for (final MapEntry(:key, :value) in flags.entries) if (value) key};
        expect(
          [for (final f in notSelectableIn('DE', const {}).keys) if (on.contains(f.dbKey)) f.name],
          isEmpty,
          reason: kind.code,
        );
      }
    }
  });
}
