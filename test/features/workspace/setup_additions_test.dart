// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3704 (configuration C3) -- the six additions beside the levels keep what every business has.
//   * For every level vector valid today, the levels and the additions of their earlier meaning switch on exactly the
//     features the levels did before.
//   * The pure evaluator, for all 4,096 answer combinations x 64 selections of the six additions, with and without
//     places: a plan from nothing never leaves a feature whose parent stays off; a missing parent is a conflict.
//   * Fixtures: a custom addition stays as it is; a dormant child stays stored; invoices alone request no money addition;
//     an addition whose parent stays off is a conflict, never applied; a tablet at the door asks bookings `simple`.
import 'package:deskilo/core/demo/seed/demo_flags.dart';
import 'package:deskilo/features/workspace/domain/setup_journey.dart';
import 'package:deskilo/features/workspace/domain/setup_level_change.dart';
import 'package:deskilo/features/workspace/domain/setup_levels.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every level vector: each process at each of its levels.
Iterable<SetupLevelVector> _vectors() sync* {
  const processes = SetupProcess.values;
  Iterable<SetupLevelVector> from(int i, SetupLevelVector acc) sync* {
    if (i == processes.length) {
      yield {...acc};
      return;
    }
    for (final l in setupLevels[processes[i]]!) {
      acc[processes[i]] = l.id;
      yield* from(i + 1, acc);
    }
  }

  yield* from(0, {});
}

SetupLevelVector _lowest() => {
  for (final p in SetupProcess.values) p: setupLevels[p]!.first.id,
};

void main() {
  test('for every level vector, the levels and their earlier additions switch on what the levels did before', () {
    var checked = 0;
    for (final vector in _vectors()) {
      final before = {
        for (final MapEntry(key: p, value: id) in vector.entries)
          for (final level in setupLevels[p]!.take(
            setupLevels[p]!.indexWhere((l) => l.id == id) + 1,
          ))
            ...setupLegacyLevelFeatures(p, level),
      };
      final after = {
        ...setupFeatureDelta(vector).on,
        for (final id in setupLegacyAdditionsOf(vector))
          ...setupAdditionOf(id)!.features,
      };
      expect(after, before, reason: '$vector');
      checked++;
    }
    expect(checked, greaterThan(1000));
  });

  for (final places in [true, false]) {
    test(
      'every answer x every selection of additions leaves no orphan (${places ? 'places' : 'no places'})',
      () {
        const questions = setupQuestions;
        for (
          var answerBits = 0;
          answerBits < 1 << questions.length;
          answerBits++
        ) {
          final answers = SetupAnswers.fromJson({
            for (final (i, q) in questions.indexed)
              q: answerBits & (1 << i) != 0,
          });
          final vector = {
            for (final MapEntry(key: p, value: r) in recommendSetupLevels(
              answers,
              booksPlaces: places,
            ).entries)
              p: r.level,
          };
          for (var pick = 0; pick < 1 << setupAdditions.length; pick++) {
            final change = planSetupLevels(
              stored: const {},
              current: _lowest(),
              chosen: vector,
              additions: {
                for (final (i, a) in setupAdditions.indexed)
                  a.id: pick & (1 << i) != 0,
              },
            );
            final on = change.switchOn.toSet();
            for (final f in on) {
              final parent = featureManifest[f]?.requires;
              if (parent != null && !on.contains(parent)) {
                fail(
                  '$f is on without $parent (answers $answerBits, additions $pick)',
                );
              }
            }
          }
        }
      },
      timeout: const Timeout(Duration(minutes: 5)),
    );
  }

  group('fixtures', () {
    final invoices = {..._lowest(), SetupProcess.money: 'invoices'};
    final storedInvoices = setupFeatureDelta(invoices).on;

    test('a custom addition (dunning on, its reminders off) stays as it is when another level changes', () {
      final stored = {...storedInvoices, WorkspaceFeature.dunning}
        ..remove(WorkspaceFeature.paymentReminders);
      expect(
        currentSetupAdditions(stored)['payment_reminders'],
        SetupAdditionState.partial,
      );
      final change = planSetupLevels(
        stored: stored,
        current: invoices,
        chosen: {...invoices, SetupProcess.presentation: 'public'},
      );
      expect(
        change.flags.keys,
        isNot(contains(WorkspaceFeature.dunning.dbKey)),
      );
      expect(
        change.flags.keys,
        isNot(contains(WorkspaceFeature.paymentReminders.dbKey)),
      );
    });

    test('a dormant child (a badge on, the kiosk off) stays stored when nothing touches the tablet', () {
      final simple = {..._lowest(), SetupProcess.bookings: 'simple'};
      final stored = {
        ...setupFeatureDelta(simple).on,
        WorkspaceFeature.qrBadges,
      };
      final change = planSetupLevels(
        stored: stored,
        current: simple,
        chosen: simple,
      );
      expect(change.isEmpty, isTrue);
    });

    test('invoices alone request none of the four money additions', () {
      final change = planSetupLevels(
        stored: const {},
        current: _lowest(),
        chosen: invoices,
      );
      for (final f in [
        WorkspaceFeature.paymentReminders,
        WorkspaceFeature.carnets,
        WorkspaceFeature.guestPasses,
      ]) {
        expect(change.switchOn, isNot(contains(f)), reason: f.name);
      }
    });

    test('an addition whose parent stays off is a conflict, never applied', () {
      final change = planSetupLevels(
        stored: const {},
        current: _lowest(),
        chosen: _lowest(),
        additions: const {'door_tablet': true},
      );
      expect(
        change.conflicts['door_tablet'],
        contains(WorkspaceFeature.placeBooking),
      );
      expect(change.switchOn, isNot(contains(WorkspaceFeature.kioskMode)));
      expect(change.additions, isEmpty);
    });

    test('a tablet at the door asks bookings simple and the door tablet, no rooms, parking or sites', () {
      const answers = SetupAnswers(doorTablet: true);
      final vector = {
        for (final MapEntry(key: p, value: r) in recommendSetupLevels(
          answers,
        ).entries)
          p: r.level,
      };
      expect(vector[SetupProcess.bookings], 'simple');
      expect(recommendSetupAdditions(answers, vector).asked, {'door_tablet'});
      final change = planSetupLevels(
        stored: const {},
        current: _lowest(),
        chosen: vector,
        additions: const {'door_tablet': true},
      );
      expect(change.switchOn, contains(WorkspaceFeature.kioskMode));
      for (final f in [
        WorkspaceFeature.meetingRooms,
        WorkspaceFeature.parking,
        WorkspaceFeature.multiSite,
      ]) {
        expect(change.switchOn, isNot(contains(f)), reason: f.name);
      }
    });
  });

  test('a file names its additions; an unknown one is kept as unsupported, a strange value is no statement', () {
    const xml =
        '<deskilo-workspace><setup><profile catalogue="2">'
        '<addition id="door_tablet" value="on"/><addition id="carnets" value="partial"/>'
        '<addition id="laundry_robot" value="on"/><addition id="stock" value="maybe"/>'
        '</profile></setup></deskilo-workspace>';
    final profile = SetupProfile.fromWorkspaceXml(xml)!;
    expect(profile.provenance.catalogueVersion, 2);
    expect(profile.additions, {'door_tablet': 'on', 'carnets': 'partial', 'laundry_robot': 'on'});
    expect(profile.unsupportedAdditions, {'laundry_robot'});
  });

  test('the Demo head shows the additions on, and the stock as custom (a stock child is left off)', () {
    final states = currentSetupAdditions(resolveEnabledFeatures(demoFeatureFlags));
    expect(states['door_tablet'], SetupAdditionState.on);
    expect(states['payment_reminders'], SetupAdditionState.on);
    expect(states['stock'], SetupAdditionState.partial);
  });
}
