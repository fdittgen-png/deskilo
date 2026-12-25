// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an addition needs first is one short line: the level that brings all of it where there is one, else at most three
// features and how many more.
import 'package:deskilo/features/workspace/domain/setup_level_change.dart';
import 'package:deskilo/features/workspace/domain/setup_levels.dart';
import 'package:deskilo/features/workspace/domain/setup_needed_level.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/feature_names.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setup_needs_first.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo/l10n/app_localizations_es.dart';
import 'package:deskilo/l10n/app_localizations_fr.dart';
import 'package:deskilo/l10n/app_localizations_it.dart';
import 'package:flutter_test/flutter_test.dart';

/// The features the level [id] of [process] adds to the ones below it.
Set<WorkspaceFeature> _adds(SetupProcess process, String id) =>
    setupLevels[process]!.singleWhere((l) => l.id == id).features;

void main() {
  group('the level that brings what is missing', () {
    test('is the one that adds it, for every level of every process', () {
      for (final MapEntry(key: process, value: levels) in setupLevels.entries) {
        for (final level in levels.where((l) => l.features.isNotEmpty)) {
          expect(levelThatBrings(level.features), (process: process, level: level.id));
        }
      }
    });

    test('is the higher one where two levels of a process are missing', () {
      expect(
        levelThatBrings({..._adds(SetupProcess.purchases, 'full'), ..._adds(SetupProcess.purchases, 'expenses')}),
        (process: SetupProcess.purchases, level: 'full'),
      );
    });

    test('is none across two processes, for a feature of no level, and for nothing', () {
      expect(
        levelThatBrings({..._adds(SetupProcess.bookings, 'simple'), ..._adds(SetupProcess.money, 'statements')}),
        isNull,
      );
      expect(levelThatBrings({..._adds(SetupProcess.money, 'statements'), WorkspaceFeature.sessions}), isNull);
      expect(levelThatBrings(const {}), isNull);
    });
  });

  group('the line', () {
    final lines = <AppLocalizations, ({String level, String four, String five})>{
      AppLocalizationsEn(): (
        level: 'It needs first: Bookings, Shared places',
        four: ' and 1 more',
        five: ' and 2 more',
      ),
      AppLocalizationsDe(): (level: 'Zuerst nötig: ', four: ' und 1 weitere', five: ' und 2 weitere'),
      AppLocalizationsFr(): (level: 'Il faut d', four: ' et 1 autre', five: ' et 2 autres'),
      AppLocalizationsEs(): (level: 'Necesita antes: ', four: ' y 1 más', five: ' y 2 más'),
      AppLocalizationsIt(): (level: 'Serve prima: ', four: ' e 1 altra', five: ' e altre 2'),
    };
    // from two processes, so that no level brings them
    const several = [
      WorkspaceFeature.sessions,
      WorkspaceFeature.placeBooking,
      WorkspaceFeature.workingHours,
      WorkspaceFeature.bookingPolicies,
      WorkspaceFeature.bookingGate,
    ];

    for (final MapEntry(key: l10n, value: said) in lines.entries) {
      test('${l10n.localeName}: the tablet at the door names the level, not its features', () {
        final change = planSetupLevels(
          stored: {WorkspaceFeature.placeBooking},
          current: currentSetupLevels({WorkspaceFeature.placeBooking}),
          chosen: currentSetupLevels({WorkspaceFeature.placeBooking}),
          additions: {'door_tablet': true},
        );
        final missing = change.conflicts['door_tablet']!;
        expect(missing.length, greaterThan(3), reason: 'the fixture lacks most of a level');
        final line = setupNeedsFirst(l10n, missing);
        expect(line, startsWith(said.level));
        expect(line, contains(l10n.setupLevelNameBookingsSimple));
        expect(line, isNot(contains(featureName(l10n, missing.first))));
      });

      test('${l10n.localeName}: features from several places are named, at most three', () {
        final names = [for (final f in several) featureName(l10n, f)];
        String line(int count) => setupNeedsFirst(l10n, several.take(count).toList());
        expect(line(3), endsWith(names.take(3).join(', ')));
        expect(line(4), endsWith('${names.take(3).join(', ')}${said.four}'));
        expect(line(5), endsWith('${names.take(3).join(', ')}${said.five}'));
      });
    }
  });
}
