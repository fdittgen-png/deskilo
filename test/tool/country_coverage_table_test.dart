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
}
