// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5116 -- writes the country coverage table into docs/domain/COUNTRY_COVERAGE.md, between its generated markers,
// from the catalogue, the installed modules, the tax reference, the capability evidence and the counter registry.
//
//   dart run tool/build_country_coverage.dart
//
// test/tool/country_coverage_table_test.dart fails when the document and its sources disagree.
import 'dart:io';

import 'country_operations/sources.dart';

void main() {
  final file = File(coverageDocPath);
  file.writeAsStringSync(withCoverageTable(file.readAsStringSync(), coverageTable(catalogueCoverage('.'))));
  stdout.writeln('wrote the coverage table of $coverageDocPath');
}
