// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5122 -- every scenario of the versioned international set (test/fixtures/i18n_scenarios.json) gets the decision it
// states from the app, no reading dimension (format locale, reader language, clock instant) moves a decision, and a
// deliberately broken copy fails on the operation it broke.
//
// Each scenario is one test, named by its id, its case, its qualification word, the fixture version, the build, the
// data revision and its modules: the quality report's test stream (the Localization row) publishes the results by
// scenario. A journey another issue builds is a skipped test naming that issue.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/features/money/application/jurisdiction/installed_coverage.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

import 'international_scenarios.dart';

Map<String, Object?> _map(Object? o) => (o! as Map).cast<String, Object?>();

Map<String, Object?> _copy(Map<String, Object?> s) => (jsonDecode(jsonEncode(s)) as Map).cast<String, Object?>();

/// The reader's sentence for a VAT filing cell, as the VAT returns screen words it.
String _vatFilingText(AppLocalizations l10n, CoverageStatus status, String country) => switch (status) {
  CoverageStatus.notApplicable => l10n.coverageVatFilingNotApplicable(country),
  CoverageStatus.unknown => l10n.coverageVatFilingUnknown(country),
  CoverageStatus.unavailable => l10n.coverageVatFilingUnavailable(country),
  CoverageStatus.needsSetup => l10n.coverageVatFilingNeedsSetup(country),
  CoverageStatus.testOnly => l10n.coverageVatFilingTestOnly(country),
  CoverageStatus.qualified => l10n.coverageVatFilingQualified(country),
  CoverageStatus.stale => l10n.coverageVatFilingStale(country),
  CoverageStatus.catalogueOnly => l10n.coverageVatFilingCatalogueOnly(country),
};

void main() {
  final fixture = loadScenarioFixture();
  final scenarios = scenariosOf(fixture);
  final version = fixture['version']! as int;
  final world = ScenarioWorld.load();
  final build = RegExp(r'^version:\s*(\S+)', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())!
      .group(1);
  final cases = _map(fixture['cases']);

  group('the scenario set', () {
    test('is versioned: a changed scenario changes the digest, and the version moves with it', () {
      expect(version, greaterThanOrEqualTo(1));
      expect(fixture['digest'], scenarioDigest(version, scenarios),
          reason: 'a scenario changed: bump `version` and write the digest this names');
    });

    test('every scenario states every dimension and every expected decision, and nothing else', () {
      final ids = <String>{};
      for (final s in scenarios) {
        expect(s.keys.toList(), scenarioDimensions, reason: '${s['id']}');
        expect(_map(s['expected']).keys.toSet(), {...scenarioOperations}..remove('modules'), reason: '${s['id']}');
        expect(ids.add(s['id']! as String), isTrue, reason: 'duplicate id ${s['id']}');
        expect(cases.keys, contains(s['case']), reason: '${s['id']} names an unknown case');
        expect(s['house'] == 'synthetic' || demoHouses.containsKey(s['house']), isTrue,
            reason: '${s['id']}: a house is a Demo house or synthetic');
      }
    });

    test('each of the nine cases has a scenario', () {
      expect(cases, hasLength(9));
      for (final c in cases.keys) {
        expect(scenarios.where((s) => s['case'] == c), isNotEmpty, reason: c);
      }
    });

    test('a Demo house is what its seed says it is', () {
      for (final s in scenarios.where((s) => s['house'] != 'synthetic')) {
        final house = demoHouses[s['house']]!();
        final issuer = _map(s['issuer']);
        final why = '${s['id']} on ${s['house']}';
        expect(issuer['country'], house.country, reason: why);
        expect(issuer['currency'], house.currency, reason: why);
        expect(issuer['time_zone'], house.timeZone, reason: why);
        if (house.vatRegime case final regime?) {
          expect(issuer['vat_registered'], regime == 'vat_registered', reason: why);
        }
      }
    });

    test('pairwise: issuer area, buyer area and buyer capacity meet in every pair; a property line meets a business abroad', () {
      final reference = world.bundle;
      String area(String issuer, String buyer) => buyer == issuer
          ? 'domestic'
          : reference.isEu(buyer)
          ? 'eu'
          : 'outside';
      final rows = [
        for (final s in scenarios)
          (
            issuer: reference.isEu(_map(s['issuer'])['country']! as String) ? 'eu' : 'outside',
            buyer: area(_map(s['issuer'])['country']! as String, _map(s['buyer'])['country']! as String),
            capacity: _map(s['buyer'])['capacity']! as String,
            supply: s['supply']! as String,
          ),
      ];
      const issuers = ['eu', 'outside'];
      const buyers = ['domestic', 'eu', 'outside'];
      const capacities = ['business', 'consumer'];
      for (final i in issuers) {
        for (final b in buyers) {
          expect(rows.any((r) => r.issuer == i && r.buyer == b), isTrue, reason: 'issuer $i x buyer $b');
        }
        for (final c in capacities) {
          expect(rows.any((r) => r.issuer == i && r.capacity == c), isTrue, reason: 'issuer $i x $c');
        }
      }
      for (final b in buyers) {
        for (final c in capacities) {
          expect(rows.any((r) => r.buyer == b && r.capacity == c), isTrue, reason: 'buyer $b x $c');
        }
      }
      expect(rows.any((r) => r.supply == 'property' && r.buyer == 'eu' && r.capacity == 'business'), isTrue);
    });

    test('the evidence kept elsewhere exists', () {
      for (final e in (fixture['elsewhere']! as List).cast<Map<String, Object?>>()) {
        expect(File(e['evidence']! as String).existsSync(), isTrue, reason: '${e['what']}');
      }
    });
  });

  group('i18n scenarios v$version · build $build · data ${world.bundle.revision}', () {
    for (final s in scenarios) {
      final modules = _map(s['modules']).values.whereType<String>().join(' ');
      test('${s['id']} [${s['case']}] · ${qualificationOf(s)} · modules ${modules.isEmpty ? 'none' : modules}', () {
        expect(scenarioMismatches(s, evaluateScenario(world, s)), isEmpty);
      });
    }
    for (final d in (fixture['deferred']! as List).cast<Map<String, Object?>>()) {
      test('${d['id']} · deferred', () {}, skip: 'held by ${d['held_by']}: ${d['why']}');
    }
  });

  group('one reading dimension at a time moves no decision', () {
    const formatLocales = ['en_US', 'en_GB', 'fr_FR', 'fr_CH', 'de_DE', 'de_CH', 'it_IT', 'es_ES', 'en_CA', 'fr_CA'];
    final readers = [for (final l in AppLocalizations.supportedLocales) l.languageCode, 'rm', ''];
    Map<String, Object?> deciding(Map<String, Object?> answer) => {for (final op in decidingOperations) op: answer[op]};

    for (final s in scenarios) {
      test(s['id']! as String, () {
        final base = jsonEncode(deciding(evaluateScenario(world, s)));
        void same(String dimension, Object? value) {
          final variant = _copy(s);
          if (dimension == 'clock') {
            variant['clock'] = {'instant': value};
          } else {
            variant[dimension] = value;
          }
          expect(jsonEncode(deciding(evaluateScenario(world, variant))), base, reason: '${s['id']}: $dimension = $value');
        }

        for (final f in formatLocales) {
          same('format_locale', f);
        }
        for (final r in readers) {
          same('language', r);
        }
        final instant = DateTime.parse(_map(s['clock'])['instant']! as String);
        for (final shift in const [Duration(hours: -13), Duration(hours: 1), Duration(hours: 11)]) {
          same('clock', instant.add(shift).toUtc().toIso8601String());
        }
      });
    }
  });

  test('a deliberately broken scenario fails on the operation it breaks, and on no other', () {
    final s = scenarios.first;
    final answer = evaluateScenario(world, s);
    for (final op in scenarioOperations) {
      final broken = _copy(s);
      if (op == 'modules') {
        broken['modules'] = {'vat_writer': 'xx.vat_filing', 'channel': null};
      } else {
        _map(broken['expected'])[op] = 'broken';
      }
      final mismatches = scenarioMismatches(broken, answer);
      expect(mismatches, hasLength(1), reason: op);
      expect(mismatches.single, contains('· $op:'));
    }
    final missing = _copy(s)..remove('reference_date');
    expect(() => evaluateScenario(world, missing), throwsA(isA<TypeError>()),
        reason: 'a dimension left out is a defect of the fixture, never a default');
  });

  test('a refusal or a gap reads in every shipped language, never as English or a placeholder', () {
    final gaps = {
      for (final s in scenarios)
        if (_map(_map(s['expected'])['coverage'])['vatFiling'] case final String cell
            when cell != 'testOnly' && cell != 'qualified')
          (_map(s['issuer'])['country']! as String, CoverageStatus.values.byName(cell)),
    };
    expect(gaps, isNotEmpty);
    for (final (country, status) in gaps) {
      final english = _vatFilingText(lookupAppLocalizations(const Locale('en')), status, country);
      for (final locale in AppLocalizations.supportedLocales) {
        final text = _vatFilingText(lookupAppLocalizations(locale), status, country);
        expect(text.trim(), isNotEmpty, reason: '$country $status ${locale.languageCode}');
        expect(text, isNot(contains('{')), reason: '$country $status ${locale.languageCode}');
        if (locale.languageCode != 'en') {
          expect(text, isNot(english), reason: '$country $status reads as English in ${locale.languageCode}');
        }
      }
    }
  });
}
