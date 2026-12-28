// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The pages of a configuration say words: a part, a row by its name and a field, never the path of the server.
import 'package:deskilo/features/workspace/domain/configuration_path.dart';
import 'package:deskilo/features/workspace/domain/template_field_registry.dart';
import 'package:deskilo/features/workspace/presentation/configuration_path_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The words for [path] in English.
ConfigurationPathWords _words(String path) =>
    configurationPathWords(lookupAppLocalizations(const Locale('en')), ConfigurationPath.of(path));

void main() {
  test('a value is told by its part, its row and its field', () {
    expect(_words('tables.services[Yoga].price_cents'), (part: 'Services', row: 'Yoga', field: 'Price'));
    expect(_words('floor_plan[Ground floor].offices[Main room].desks[Desk 2].seats[B1].x').row,
        'Ground floor · Main room · Desk 2 · B1');
    expect(_words('workspace.booking_rules.max_duration_minutes').field, 'Maximum duration');
    expect(_words('tables.price_rule_lines[O:Ground/Room 1.5].price_minor').row, 'O:Ground/Room 1.5',
        reason: 'a dot in a name does not end the row');
  });

  test('a field without a word is another detail, and a key made by the server is not shown as a name', () {
    expect(_words('tables.charge_codes[Cleaning].free_from_minor').field, 'another detail');
    expect(_words('tables.services[0123456789abcdef].price_cents').row, isEmpty);
    expect(_words('tables.of_a_newer_server[X].y_z').part, 'another detail');
  });

  test('no part and no field of the registry shows its technical name, in any language', () {
    final technical = <String>[];
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      for (final spec in templateFieldRegistry()) {
        final path = spec.id.replaceAll('[]', '[Name]').replaceAll('{locale}', 'fr');
        final words = configurationPathWords(l10n, ConfigurationPath.of(path));
        if ('${words.part} ${words.field}'.contains(RegExp(r'[a-z]_[a-z]|\[|\]|tables\.|workspace\.'))) {
          technical.add('$locale ${spec.id}: ${words.part} / ${words.field}');
        }
      }
    }
    expect(technical, isEmpty);
  });
}
