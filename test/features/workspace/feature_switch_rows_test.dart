// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2494 / #2603 -- which switches the Features screen lists, as a table on
// the decision (no taps): a query finds a row by the start of the words of its
// name, its description or its "Requires" line, those found by name first;
// "Changed" keeps the rows whose stored state is not the one the business
// started with; the maturity filter drops rows; the Changed count is every row
// that moved, whatever the filters.
import 'package:deskilo/core/demo/data/business_kind_profiles.g.dart';
import 'package:deskilo/features/workspace/domain/business_kind.dart';
import 'package:deskilo/features/workspace/domain/business_start_draft.dart';
import 'package:deskilo/features/workspace/domain/business_start_plan.dart';
import 'package:deskilo/features/workspace/domain/feature_switch_rows.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/feature_row_text.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

const _calendar = FeatureManifestEntry(
  feature: WorkspaceFeature.calendarTab,
  tier: FeatureTier.core,
  surface: FeatureSurface.calendar,
);
const _badge = FeatureManifestEntry(
  feature: WorkspaceFeature.badgeSignIn,
  tier: FeatureTier.core,
  surface: FeatureSurface.reserve,
  defaultOn: false,
  requires: WorkspaceFeature.nfcBadges,
);
const _money = FeatureManifestEntry(
  feature: WorkspaceFeature.moneyTab,
  tier: FeatureTier.core,
  surface: FeatureSurface.money,
);

const _manifest = [_calendar, _badge, _money];

const _text = <WorkspaceFeature, FeatureRowText>{
  WorkspaceFeature.calendarTab: (
    name: 'Calendar tab',
    description: 'Shows closed days and events',
    requires: null,
  ),
  WorkspaceFeature.badgeSignIn: (
    name: 'Sign in with a badge',
    description: 'A card opens the app',
    requires: 'Requires RFID / NFC badges',
  ),
  WorkspaceFeature.moneyTab: (
    name: 'Money tab',
    description: 'Invoices and payments',
    requires: null,
  ),
};

/// What the business of these tests started with.
const _start = {WorkspaceFeature.calendarTab, WorkspaceFeature.moneyTab};

/// Whether a switch was moved from [_start].
bool Function(FeatureManifestEntry) _moved(Set<WorkspaceFeature> raw) =>
    (entry) => featureChanged(entry, raw: raw, start: _start);

/// The functions of the whole registry that [query] finds in English, by name, in the order they are listed.
List<String> _found(String query) {
  final l10n = AppLocalizationsEn();
  return [
    for (final entry in featureSwitchRows(
      featureManifest.values,
      changed: (_) => false,
      query: query,
      changedOnly: false,
      maturityMatches: (_) => true,
      textOf: (entry) => featureRowText(l10n, entry),
    ).rows)
      featureRowText(l10n, entry).name,
  ];
}

/// The rows shown, by feature, for one combination of the filters.
List<WorkspaceFeature> _shown({
  Set<WorkspaceFeature> raw = const {
    WorkspaceFeature.calendarTab,
    WorkspaceFeature.moneyTab,
  },
  String query = '',
  bool changedOnly = false,
  Set<WorkspaceFeature> immature = const {},
}) => [
  for (final entry in featureSwitchRows(
    _manifest,
    changed: _moved(raw),
    query: query,
    changedOnly: changedOnly,
    maturityMatches: (entry) => !immature.contains(entry.feature),
    textOf: (entry) => _text[entry.feature]!,
  ).rows)
    entry.feature,
];

void main() {
  group('which rows a query finds', () {
    final table = <String, (String, List<WorkspaceFeature>)>{
      'no query lists every row, in manifest order': (
        '',
        [
          WorkspaceFeature.calendarTab,
          WorkspaceFeature.badgeSignIn,
          WorkspaceFeature.moneyTab,
        ],
      ),
      'a part of the name': ('sign in with', [WorkspaceFeature.badgeSignIn]),
      'the name in another case': ('MONEY', [WorkspaceFeature.moneyTab]),
      'a word only the description holds': (
        'closed days',
        [WorkspaceFeature.calendarTab],
      ),
      'a word only the Requires line holds': (
        'nfc badges',
        [WorkspaceFeature.badgeSignIn],
      ),
      'the start of a word every row holds, the row it names first': (
        'a',
        [
          WorkspaceFeature.badgeSignIn,
          WorkspaceFeature.calendarTab,
          WorkspaceFeature.moneyTab,
        ],
      ),
      'two words, in any order, both must match': ('tab money', [WorkspaceFeature.moneyTab]),
      'two words of which one is nowhere': ('money closed', []),
      'a word of the name and one of the description': ('calendar closed', [WorkspaceFeature.calendarTab]),
      'the middle of a word finds nothing': ('lendar', []),
      'nothing matching': ('zzzznope', []),
    };
    for (final MapEntry(key: name, value: (query, shown)) in table.entries) {
      test(name, () => expect(_shown(query: query), shown));
    }
  });

  group('Changed and maturity', () {
    test('Changed keeps a default-off row that is on', () {
      expect(
        _shown(
          raw: const {
            WorkspaceFeature.calendarTab,
            WorkspaceFeature.badgeSignIn,
            WorkspaceFeature.moneyTab,
          },
          changedOnly: true,
        ),
        [WorkspaceFeature.badgeSignIn],
      );
    });

    test('Changed keeps a default-on row that is off', () {
      expect(
        _shown(raw: const {WorkspaceFeature.calendarTab}, changedOnly: true),
        [WorkspaceFeature.moneyTab],
      );
    });

    test('Changed at the defaults shows nothing', () {
      expect(_shown(changedOnly: true), isEmpty);
    });

    test('Changed and a query narrow together', () {
      expect(
        _shown(
          raw: const {WorkspaceFeature.badgeSignIn},
          changedOnly: true,
          query: 'money',
        ),
        [WorkspaceFeature.moneyTab],
      );
    });

    test('the maturity filter drops its rows', () {
      expect(
        _shown(immature: const {WorkspaceFeature.calendarTab}),
        [WorkspaceFeature.badgeSignIn, WorkspaceFeature.moneyTab],
      );
    });
  });

  group('the Changed count', () {
    test('counts every row away from its default, whatever is filtered', () {
      final result = featureSwitchRows(
        _manifest,
        changed: _moved(const {WorkspaceFeature.badgeSignIn}),
        query: 'zzzznope',
        changedOnly: true,
        maturityMatches: (_) => false,
        textOf: (entry) => _text[entry.feature]!,
      );
      expect(result.rows, isEmpty);
      // badgeSignIn on (default off), calendarTab and moneyTab off (default on).
      expect(result.changedCount, 3);
    });

    test('is zero at the defaults', () {
      final result = featureSwitchRows(
        _manifest,
        changed: _moved(const {WorkspaceFeature.calendarTab, WorkspaceFeature.moneyTab}),
        query: '',
        changedOnly: false,
        maturityMatches: (_) => true,
        textOf: (entry) => _text[entry.feature]!,
      );
      expect(result.changedCount, 0);
    });
  });

  group('a new business has moved nothing', () {
    final kinds = [
      for (final (i, e) in businessKindProfiles.entries.indexed) BusinessKind(code: e.key, sortOrder: i, profile: e.value),
    ];
    /// How many switches count as changed in a business that stores [raw] and started with [start].
    int changedIn(Set<WorkspaceFeature> raw, Set<WorkspaceFeature> start) =>
        featureManifest.values.where((e) => featureChanged(e, raw: raw, start: start)).length;

    test('of a kind nobody has said', () {
      expect(changedIn(resolveEnabledFeatures(defaultFeatureFlagsForNewWorkspace()), generalStartFeatures), 0);
    });

    for (final kind in KnownBusinessKind.values) {
      test('of the kind ${kind.code}, and one switch moved is one', () {
        const place = (country: 'FR', hasVat: true);
        // stored as the creation stores it: the general start, and over it what the kind sends
        final stored = resolveEnabledFeatures({
          ...defaultFeatureFlagsForNewWorkspace(),
          ...planBusinessStart(BusinessStartDraft(kind: kind), place: place, kinds: kinds, rates: const []).start.flags,
        });
        final start = startFeaturesOf(BusinessStartDraft(kind: kind), place: place, kinds: kinds);
        expect(changedIn(stored, start), 0);
        expect(changedIn({...stored}..remove(WorkspaceFeature.invoicing), start), start.contains(WorkspaceFeature.invoicing) ? 1 : 0);
      });
    }

    test('a studio starts with more than the general start', () {
      final start = startFeaturesOf(
        const BusinessStartDraft(kind: KnownBusinessKind.studio),
        place: (country: 'FR', hasVat: true),
        kinds: kinds,
      );
      expect(changedIn(start, generalStartFeatures), greaterThan(0));
    });
  });

  test('"VAT" finds the VAT functions first, and none by the middle of a word', () {
    final found = _found('VAT');
    expect(found.first, contains('VAT'));
    final byName = found.where((n) => n.contains('VAT')).length;
    expect(byName, greaterThan(1));
    expect(found.take(byName), everyElement(contains('VAT')));
    final l10n = AppLocalizationsEn();
    for (final entry in featureManifest.values) {
      final text = featureRowText(l10n, entry);
      if (!found.contains(text.name)) continue;
      expect('${text.name} ${text.description} ${text.requires}', matches(RegExp(r'\bVAT', caseSensitive: false)));
    }
  });

  test('the words are read only for rows the other filters keep', () {
    final read = <WorkspaceFeature>[];
    featureSwitchRows(
      _manifest,
      changed: _moved(const {WorkspaceFeature.calendarTab, WorkspaceFeature.moneyTab}),
      query: 'x',
      changedOnly: false,
      maturityMatches: (entry) => entry.feature != WorkspaceFeature.moneyTab,
      textOf: (entry) {
        read.add(entry.feature);
        return _text[entry.feature]!;
      },
    );
    expect(read, [WorkspaceFeature.calendarTab, WorkspaceFeature.badgeSignIn]);
  });
}
