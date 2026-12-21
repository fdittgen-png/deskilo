// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5116 -- docs/domain/COUNTRY_COVERAGE.md is what its sources produce today (`dart run
// tool/build_country_coverage.dart` rewrites it), and the counter registry is read as the migrations leave it.
import 'dart:io';

import 'package:deskilo/features/money/domain/country_coverage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/country_operations/sources.dart';

void main() {
  test('the coverage table is current', () {
    final doc = File(coverageDocPath).readAsStringSync();
    expect(withCoverageTable(doc, coverageTable(catalogueCoverage('.'))), doc,
        reason: 'run `dart run tool/build_country_coverage.dart`');
  });

  test('the counter registry carries the adapters the migrations installed, and refuses none of their rows', () {
    final registry = counterRegistry('.');
    bool sells(String c, String regime) => registry[c]![regime]!
        .where((r) => r.operation == 'issue_receipt' || r.operation == 'reconcile_tender')
        .every((r) => r.supported);
    expect(sells('DE', 'register_required'), isTrue, reason: 'the TSE adapter (1067)');
    expect(sells('FR', 'register_required'), isTrue, reason: 'the French journal (1072)');
    expect(sells('ES', 'register_required'), isFalse);
    expect(registry['DE']!['none']!.every((r) => !r.confirmed), isTrue);
  });

  test('every operation that reads evidence names a capability of the manifest', () {
    expect(evidenceStandings('.').keys, containsAll(coverageCapabilities.keys));
  });

  test('the server generates the public holidays of the countries its rules name', () {
    expect(serverHolidayCountries('.'), {'FR', 'DE'});
  });

  test('the holiday source names what it was measured to list, and nothing for a country it was not', () {
    expect(holidaySourceOf('AT'), 'regional');
    expect(holidaySourceOf('BE'), 'national only');
    expect(holidaySourceOf('NZ'), isNull);
  });

  test('no country-scoped record is in the manifest yet, so none qualifies a country', () {
    expect(countryRecords('.'), isEmpty);
  });

  group('country-scoped records', () {
    Map<String, Object?> record(String standing, String environment, {String country = 'FR'}) => {
      'standing': standing,
      'country': country,
      'operation': 'archive',
      'environment': environment,
      'release': '2026.12.1',
      'channel': 'production',
    };
    EvidenceStanding? read(List<Map<String, Object?>> evidence) => countryRecordsOf({
      'capabilities': [
        {
          'id': 'x',
          'evidence': [
            {'standing': 'gated'},
            ...evidence,
          ],
        },
      ],
    })['FR']?[CoverageOperation.archive]?.standing;

    test('a passing production record whose component has not moved is production', () {
      expect(read([record('recorded', 'production')]), EvidenceStanding.production);
    });

    test('a moved production record is stale; a sandbox one, or one that did not pass, stays gated', () {
      expect(read([record('stale', 'production')]), EvidenceStanding.stale);
      expect(read([record('recorded', 'sandbox')]), EvidenceStanding.gated);
      expect(read([record('unverified', 'production')]), EvidenceStanding.gated);
    });

    test('the best record of a country and operation wins, whatever the order', () {
      final all = [record('stale', 'production'), record('recorded', 'production'), record('recorded', 'sandbox')];
      expect(read(all), EvidenceStanding.production);
      expect(read(all.reversed.toList()), EvidenceStanding.production);
    });

    test('a record names only its own country', () {
      expect(read([record('recorded', 'production', country: 'DE')]), isNull);
    });
  });
}
