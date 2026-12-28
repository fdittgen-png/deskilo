// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a configuration brings, said in words: the six ready-made ones in two languages, and rows of a business.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/demo/data/fake_workspace_templates.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/features/workspace/domain/configuration_brings.dart';
import 'package:deskilo/features/workspace/domain/configuration_rows.dart';
import 'package:deskilo/features/workspace/domain/template_inspection.dart';
import 'package:deskilo/features/workspace/presentation/configuration_brings_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/ready_made_templates.dart';

/// The parts of [fields] in [language] as a person reads them: the heading, then each line with what stands beneath it.
List<String> _said(List<TemplateFieldRecord> fields, String language) => [
  for (final part in configurationBringsWords(
    lookupAppLocalizations(Locale(language)),
    AppFormat(locale: language, currencyCode: 'EUR', clock: ClockPref.h24),
    ConfigurationBrings.of(fields),
  )) ...[
    '# ${part.title}',
    for (final line in part.lines) [line.name, if (line.detail.isNotEmpty) line.detail].join(' | '),
  ],
];

/// The ready-made configuration for [kind] in [language].
List<String> _ready(String kind, String language) {
  final template = readyMade(kind);
  final row = jsonDecode(File('supabase/templates/ready_$kind.json').readAsStringSync()) as Map<String, Object?>;
  return _said(inspectionOfStored(template, StoredConfiguration(template.id, row, language)).fields, language);
}

/// One [value] at [path], of the entry [id] of the server's registry.
TemplateFieldRecord _field(String path, String id, Object? value) =>
    TemplateFieldRecord(path: path, id: id, value: value, disposition: TemplateFieldDisposition.present);

void main() {
  setUpAll(initializeDateFormatting);

  for (final (kind, language, said) in _expected) {
    test('$kind in $language', () => expect(_ready(kind, language).join('\n'), said.join('\n')));
  }

  test('rows a person made: closing days by name, a price stated, passes by the week', () {
    TemplateFieldRecord row(String table, String name, String column, Object? value) =>
        _field('tables.$table[$name].$column', 'tables.$table[].$column', value);
    final said = _said([
      row('services', 'A. Smith [new]', 'name', 'A. Smith [new]'),
      row('services', 'A. Smith [new]', 'price_cents', 1500),
      row('services', 'A. Smith [new]', 'duration_minutes', 150),
      row('services', 'A. Smith [new]', 'activity', null),
      row('session_entitlement_products', 'Weekly', 'name', 'Weekly'),
      row('session_entitlement_products', 'Weekly', 'quota', 2),
      row('session_entitlement_products', 'Weekly', 'quota_period', 'week'),
      row('closure_days', '2027-12-24', 'day', '2027-12-24'),
      row('closure_days', '2027-12-24', 'reason', 'Christmas Eve'),
      row('closure_days', '2027-01-02', 'day', '2027-01-02'),
      _field('workspace.booking_rules.open_weekdays', 'workspace.booking_rules.open_weekdays', [1, 2, 4, 5, 6]),
    ], 'en');
    expect(said, [
      '# 1 service', 'A. Smith [new] | 2 h 30 min',
      '# 1 pass', 'Weekly | 2 sessions a week',
      '# Opening hours', 'Monday, Tuesday and Thursday to Saturday',
      '# Closure days', 'Jan 2, 2027', 'Christmas Eve | Dec 24, 2027',
    ]);
  });

  test('settings alone bring nothing to name', () {
    expect(_said([_field('workspace.currency_code', 'workspace.currency_code', 'EUR')], 'en'), isEmpty);
  });
}

/// The six ready-made configurations, each in German and in English.
const _expected = <(String, String, List<String>)>[
  ('studio', 'de', [
    '# 3 Unterrichtsstunden',
    'Yogastunde | 60 min · 12 Plätze · Übungsraum',
    'Sanftes Yoga | 75 min · 12 Plätze · Übungsraum',
    'Pilatesstunde | 55 min · 10 Plätze · Übungsraum',
    '# 1 Kurs',
    'Yogakurs für Anfänger | 75 min · 10 Plätze · Übungsraum',
    '# 1 Termin',
    'Einzelstunde | 60 min · Übungsraum',
    '# 2 Karten',
    'Probestunde | 1 Termin, 30 Tage gültig',
    'Zehnerkarte | 10 Termine, 180 Tage gültig',
    '# Preise',
    'Preise legen Sie selbst fest.',
    '# Räume',
    'Übungsraum | 12 Plätze',
    '# Öffnungszeiten',
    'Montag bis Samstag, 08:00–21:00',
    '# Schließtage',
    'Gesetzliche Feiertage Ihres Landes, für 2 Jahre',
    '# Funktionen',
    '18 Funktionen kommen dazu',
  ]),
  ('studio', 'en', [
    '# 3 classes',
    'Yoga class | 60 min · 12 places · Practice room',
    'Gentle yoga | 75 min · 12 places · Practice room',
    'Pilates class | 55 min · 10 places · Practice room',
    '# 1 course',
    'Yoga course for beginners | 75 min · 10 places · Practice room',
    '# 1 appointment',
    'Private lesson | 60 min · Practice room',
    '# 2 passes',
    'Trial class | 1 session, valid 30 days',
    'Pass for 10 classes | 10 sessions, valid 180 days',
    '# Prices',
    'You set the prices yourself.',
    '# Rooms',
    'Practice room | 12 places',
    '# Opening hours',
    'Monday to Saturday, 08:00–21:00',
    '# Closure days',
    'Public holidays of your country, for 2 years',
    '# Features',
    '18 features are added',
  ]),
  ('salon', 'de', [
    '# 5 Termine',
    'Haarschnitt | 45 min · Platz 1, Platz 2',
    'Waschen, Schneiden, Föhnen | 60 min · Platz 1, Platz 2',
    'Waschen und Föhnen | 30 min · Platz 1, Platz 2',
    'Kinderhaarschnitt | 30 min · Platz 1, Platz 2',
    'Haarfarbe | 90 min · Platz 1, Platz 2',
    '# Preise',
    'Preise legen Sie selbst fest.',
    '# Räume',
    'Platz 1 | 1 Platz',
    'Platz 2 | 1 Platz',
    '# Öffnungszeiten',
    'Dienstag bis Samstag, 09:00–18:30',
    '# Schließtage',
    'Gesetzliche Feiertage Ihres Landes, für 2 Jahre',
    '# Funktionen',
    '16 Funktionen kommen dazu',
  ]),
  ('salon', 'en', [
    '# 5 appointments',
    'Haircut | 45 min · Chair 1, Chair 2',
    'Wash, cut and blow-dry | 60 min · Chair 1, Chair 2',
    'Wash and blow-dry | 30 min · Chair 1, Chair 2',
    "Children's haircut | 30 min · Chair 1, Chair 2",
    'Hair colour | 90 min · Chair 1, Chair 2',
    '# Prices',
    'You set the prices yourself.',
    '# Rooms',
    'Chair 1 | 1 place',
    'Chair 2 | 1 place',
    '# Opening hours',
    'Tuesday to Saturday, 09:00–18:30',
    '# Closure days',
    'Public holidays of your country, for 2 years',
    '# Features',
    '16 features are added',
  ]),
  ('practice', 'de', [
    '# 4 Termine',
    'Ersttermin | 60 min · Behandlungsraum',
    'Folgetermin | 30 min · Behandlungsraum',
    'Langer Termin | 90 min · Behandlungsraum',
    'Videotermin | 30 min · Online',
    '# 1 Karte',
    'Serie von 6 Behandlungen | 6 Termine, 365 Tage gültig',
    '# Preise',
    'Preise legen Sie selbst fest.',
    '# Räume',
    'Behandlungsraum | 1 Platz',
    '# Öffnungszeiten',
    'Montag bis Freitag, 08:00–18:00',
    '# Schließtage',
    'Gesetzliche Feiertage Ihres Landes, für 2 Jahre',
    '# Funktionen',
    '16 Funktionen kommen dazu',
  ]),
  ('practice', 'en', [
    '# 4 appointments',
    'First appointment | 60 min · Treatment room',
    'Follow-up appointment | 30 min · Treatment room',
    'Long appointment | 90 min · Treatment room',
    'Video appointment | 30 min · Online',
    '# 1 pass',
    'Series of 6 treatments | 6 sessions, valid 365 days',
    '# Prices',
    'You set the prices yourself.',
    '# Rooms',
    'Treatment room | 1 place',
    '# Opening hours',
    'Monday to Friday, 08:00–18:00',
    '# Closure days',
    'Public holidays of your country, for 2 years',
    '# Features',
    '16 features are added',
  ]),
  ('shop', 'de', [
    '# 5 Artikel',
    'Notizbuch | Schreibwaren',
    'Kugelschreiber | Schreibwaren · Karton mit 12 Stück',
    'Grußkarte | Schreibwaren',
    'Kerze | Geschenke · Karton mit 12 Stück',
    'Geschenktüte | Verpackung',
    '# Preise',
    'Preise legen Sie selbst fest.',
    '# Öffnungszeiten',
    'Montag bis Samstag, 10:00–19:00',
    '# Schließtage',
    'Gesetzliche Feiertage Ihres Landes, für 2 Jahre',
    '# Funktionen',
    '22 Funktionen kommen dazu',
  ]),
  ('shop', 'en', [
    '# 5 articles',
    'Notebook | Stationery',
    'Ballpoint pen | Stationery · Box of 12',
    'Greeting card | Stationery',
    'Candle | Gifts · Box of 12',
    'Gift bag | Packaging',
    '# Prices',
    'You set the prices yourself.',
    '# Opening hours',
    'Monday to Saturday, 10:00–19:00',
    '# Closure days',
    'Public holidays of your country, for 2 years',
    '# Features',
    '22 features are added',
  ]),
  ('service', 'de', [
    '# 4 Leistungen',
    'Erstbesuch | 45 min',
    'Anfahrt',
    'Arbeitsstunde | 60 min',
    'Regelmäßige Wartung | 2 Stunden',
    '# Preise',
    'Preise legen Sie selbst fest.',
    '# Öffnungszeiten',
    'Montag bis Freitag, 08:00–17:00',
    '# Schließtage',
    'Gesetzliche Feiertage Ihres Landes, für 2 Jahre',
    '# Funktionen',
    '14 Funktionen kommen dazu',
  ]),
  ('service', 'en', [
    '# 4 services',
    'First visit | 45 min',
    'Call-out',
    'Hour of work | 60 min',
    'Regular maintenance | 2 hours',
    '# Prices',
    'You set the prices yourself.',
    '# Opening hours',
    'Monday to Friday, 08:00–17:00',
    '# Closure days',
    'Public holidays of your country, for 2 years',
    '# Features',
    '14 features are added',
  ]),
  ('freelancer', 'de', [
    '# 5 Leistungen',
    'Erstgespräch | 60 min',
    'Arbeitsstunde | 60 min',
    'Arbeitstag | 8 Stunden',
    'Workshop | 4 Stunden',
    'Arbeit zum Festpreis',
    '# Preise',
    'Preise legen Sie selbst fest.',
    '# Öffnungszeiten',
    'Montag bis Freitag, 09:00–18:00',
    '# Schließtage',
    'Gesetzliche Feiertage Ihres Landes, für 2 Jahre',
    '# Funktionen',
    '12 Funktionen kommen dazu',
  ]),
  ('freelancer', 'en', [
    '# 5 services',
    'First meeting | 60 min',
    'Hour of work | 60 min',
    'Day of work | 8 hours',
    'Workshop | 4 hours',
    'Work at a fixed price',
    '# Prices',
    'You set the prices yourself.',
    '# Opening hours',
    'Monday to Friday, 09:00–18:00',
    '# Closure days',
    'Public holidays of your country, for 2 years',
    '# Features',
    '12 features are added',
  ]),
];
