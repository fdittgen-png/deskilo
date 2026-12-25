// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3707 (C6 §4) -- the written model of the configuration space a business sets up, read from the registries so a
// new kind, addition or country-bound feature reaches it without an edit here.
//
// Factors and their finite values:
// - kind: every business kind singly, and every ordered pair (primary, further) -- the app lets a business add further
//   kinds to its primary one (#4619); order matters, the primary's offs apply and the further kind's ons.
// - country: one class per distinct availability of the country-bound features. Representatives are every country a
//   manifest entry names, one EU member it does not name, one country outside the EU, and "unknown" (not set yet,
//   which restricts nothing); countries with the same availability fold into one class, listed with the countries it
//   stands for.
// - one factor per declared addition (`setupAdditions`): chosen or not.
// - undecided: whether the business left its optional areas undecided.
//
// Structural constraint: an undecided business has chosen no addition (an addition is a decision). The model completes a
// target by that rule itself (extendConfiguration): with some twenty yes-or-no factors nobody tries every input.
// Expected conflicts: none is declared today -- every admissible input must evaluate without one. A rule added here
// comes with the configurator's explicit refusal it predicts.
// Left out, with its owner: provider readiness (known/unknown) is a terminal consumer checked by #3706's own tests,
// not an input of this pure evaluator.
import 'package:deskilo/core/demo/data/business_kind_repository.dart';
import 'package:deskilo/features/workspace/domain/business_kind_proposal.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/setup_addition.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';

import 'coverage.dart';

/// A country class: its representative (empty: unknown) and the countries it stands for.
typedef CountryClass = ({String representative, List<String> standsFor});

/// The country classes the manifest's country-bound features make.
List<CountryClass> countryClasses() {
  final bound = [
    for (final MapEntry(key: f, value: e) in featureManifest.entries)
      if (e.availableIn != null) (f, e.availableIn!),
  ];
  final named = {
    for (final (_, codes) in bound)
      for (final code in codes)
        if (code != featureCountriesEu) code,
  }.toList()..sort();
  final candidates = [...named, 'IT', 'CH', ''];
  final bySignature = <String, List<String>>{};
  for (final country in candidates) {
    final signature = [
      for (final (f, codes) in bound)
        if (featureAvailableIn(codes, country)) f.name,
    ].join(',');
    (bySignature[signature] ??= []).add(country);
  }
  return [
    for (final countries in bySignature.values)
      (representative: countries.first, standsFor: countries),
  ];
}

/// The kind values: singly, then ordered pairs `primary+further`.
List<String> kindValues() {
  final kinds = [for (final k in KnownBusinessKind.values) k.code];
  return [
    ...kinds,
    for (final a in kinds)
      for (final b in kinds)
        if (a != b) '$a+$b',
  ];
}

/// Whether [row] can be an input: a business that left its optional areas undecided has chosen no addition.
bool configurationAdmits(CoverageRow row) =>
    row['undecided'] == 'no' ||
    row.entries.every((e) => !e.key.startsWith('addition:') || e.value == 'no');

/// An input with the values of [fixed] among [factors], or null when there is none. What is not fixed takes its first
/// value, "no" for every addition and for undecided: only an undecided business with a chosen addition has none.
CoverageRow? extendConfiguration(List<Factor> factors, CoverageRow fixed) {
  final row = {for (final f in factors) f.name: fixed[f.name] ?? f.values.first};
  return configurationAdmits(row) ? row : null;
}

/// The model, at strength [strength].
CoverageModel configurationModel({int strength = 3}) {
  final countries = countryClasses();
  final factors = [
    Factor('kind', kindValues()),
    Factor('country', [
      for (final c in countries)
        if (c.representative.isEmpty) 'unknown' else c.representative,
    ]),
    for (final a in setupAdditions)
      Factor('addition:${a.id}', const ['no', 'yes']),
    const Factor('undecided', ['no', 'yes']),
  ];
  return CoverageModel(
    strength: strength,
    factors: factors,
    admissible: configurationAdmits,
    extend: (fixed) => extendConfiguration(factors, fixed),
  );
}

/// What one input sets up: the kind's proposal on a new workspace, then the chosen additions.
typedef Evaluation = ({
  BusinessKindProposal proposal,
  Set<WorkspaceFeature> effective,
  String? country,
});

/// Evaluates [row] with the app's pure functions: the kind (or pair) proposed on a new workspace, the chosen additions
/// switched on with their parents, the effective features in the row's country.
Evaluation evaluate(CoverageRow row) {
  final kinds = row['kind']!.split('+');
  final profile = combinedProfile(demoKindProfile(kinds.first), [
    for (final k in kinds.skip(1)) demoKindProfile(k),
  ]);
  final country = row['country'] == 'unknown' ? null : row['country'];
  final byKey = WorkspaceFeature.values.asNameMap();
  final raw = {
    for (final MapEntry(:key, :value)
        in defaultFeatureFlagsForNewWorkspace().entries)
      if (value && byKey[key] != null) byKey[key]!,
  };
  final proposal = proposalFor(profile: profile, raw: raw, country: country);
  final next = {...raw};
  proposal.flags.forEach(
    (key, on) => on ? next.add(byKey[key]!) : next.remove(byKey[key]),
  );
  for (final a in setupAdditions) {
    if (row['addition:${a.id}'] != 'yes') continue;
    for (final f in a.features) {
      next
        ..add(f)
        ..addAll(requirementChain(f));
    }
  }
  return (
    proposal: proposal,
    effective: effectiveFeatures(next, country: country),
    country: country,
  );
}
