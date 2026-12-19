// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5115 -- no production code reads an unknown or missing country as another
// one. The catalogue answers a code strictly (`CountryCatalog.resolve`,
// `CountryCatalog.lookup`): it has no lenient lookup and no fallback country,
// and nothing under `lib/` searches its list with a fallback of its own. The
// operator's configured default country is a SUGGESTION for a new business
// only (`initialCountryFor`): no other file reads it.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

const _catalogue = 'lib/core/country/country_catalog.dart';

/// The only readers of `locale.default_country`: where it is defined, the
/// onboarding suggestion, and its label in the configurator.
const _defaultCountryReaders = {
  'lib/core/settings/region_defaults.dart',
  'lib/core/locale/device_locale.dart',
  'lib/features/workspace/presentation/settings_labels.dart',
};

String _code(File f) => f
    .readAsLinesSync()
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

String _path(File f) => f.path.replaceAll('\\', '/').replaceFirst(RegExp(r'^.*?(?=lib/)'), '');

void main() {
  test('the catalogue answers strictly: no lenient lookup, no fallback country', () {
    final code = _code(File(_catalogue));
    expect(code, isNot(contains('byCode')), reason: 'the lenient lookup read an unknown code as France');
    expect(code, isNot(contains('orElse')), reason: 'a lookup with a fallback reads one country as another');
    expect(code, isNot(contains(RegExp(r"'[A-Z]{2}'"))), reason: 'the catalogue names no country of its own');
  });

  test('no file under lib/ looks a country up with a fallback of its own', () {
    final offenders = [
      for (final f in handWrittenDartFiles('lib'))
        if (_path(f) != _catalogue)
          if (RegExp(r'CountryCatalog\s*\.\s*(byCode|countries\s*\.\s*firstWhere)').hasMatch(_code(f)))
            _path(f),
    ];
    expect(offenders, isEmpty, reason: 'use CountryCatalog.resolve or CountryCatalog.lookup (#5115)');
  });

  test('the configured default country is read for the onboarding suggestion only', () {
    final offenders = [
      for (final f in handWrittenDartFiles('lib'))
        if (!_defaultCountryReaders.contains(_path(f)))
          if (RegExp(r'localeDefaultCountry|regionDefaultsProvider\)\s*\.\s*country\b|locale\.default_country')
              .hasMatch(_code(f)))
            _path(f),
    ];
    expect(offenders, isEmpty,
        reason: 'an operator default is a suggestion a person confirms, never a business fact (#5115)');
  });
}
