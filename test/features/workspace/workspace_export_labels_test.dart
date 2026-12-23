// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2861 — the person-facing workbook is in the reader's language; the
// CSV machine copy keeps the stable keys whatever the language.
import 'package:deskilo/features/workspace/domain/workspace_export_labels.dart';
import 'package:deskilo/features/workspace/presentation/workspace_export_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_xlsx/deskilo_xlsx.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

final _sheets = [
  XlsxSheet(
    name: 'Check-ins',
    rows: [
      ['reservation_id', 'starts_at', 'brand_new_column'],
      ['r1', DateTime(2026, 5, 13, 9), const XlsxAmount(12.5)],
    ],
  ),
  const XlsxSheet(
    name: 'book_profiles',
    rows: [
      ['id'],
    ],
  ),
];

List<XlsxSheet> _in(String language) => localizeExportSheets(
  _sheets,
  workspaceExportLabels(lookupAppLocalizations(Locale(language))),
);

void main() {
  _valuesTest();
  test('the headers and sheet names are in the reader\'s language', () {
    final en = _in('en');
    final fr = _in('fr');
    expect(en.first.name, 'Attendance');
    expect(fr.first.name, 'Présences');
    // The id column goes last; what a reader looks for comes first.
    expect(en.first.rows.first, ['Starts', 'Brand new column', 'Booking']);
    expect(fr.first.rows.first, ['Début', 'Brand new column', 'Réservation']);
    expect(fr.last.name, 'Profils comptables');
    expect(
      fr.first.rows[1],
      [..._sheets.first.rows[1].skip(1), 'r1'],
      reason: 'only names, headers and the order change, never a value',
    );
  });

  test('the CSV copy keeps the stable keys in every language', () {
    final csv = exportSheetCsv(_sheets.first);
    expect(
      csv.split('\r\n').first,
      'reservation_id,starts_at,brand_new_column',
    );
    expect(csv, contains('r1,2026-05-13T09:00:00.000,12.5'));
    expect(exportKeyOf('Check-ins'), 'check_ins');
  });

  test('text stays text in the CSV copy, a number and a phone number stay as they are', () {
    String cell(Object? value) => exportSheetCsv(
      XlsxSheet(name: 'Users', rows: [
        ['name'],
        [value],
      ]),
    ).split('\r\n')[1];
    expect(cell('=Anna'), "'=Anna");
    expect(cell('@anna'), "'@anna");
    expect(cell('+Anna'), "'+Anna");
    expect(cell('-Anna, Paris'), '"\'-Anna, Paris"');
    expect(cell('\tAnna'), "'\tAnna");
    expect(cell('+33 6 12 34 56 78'), '+33 6 12 34 56 78');
    expect(cell('+49 (30) 12.34/56-78'), '+49 (30) 12.34/56-78');
    expect(cell('Anna'), 'Anna');
    expect(cell(-12), '-12');
    expect(cell(const XlsxAmount(-12.5)), '-12.5');
    expect(cell(false), 'false');
    expect(cell(null), '');
    // The header row is keys, never text of a person.
    expect(
      exportSheetCsv(const XlsxSheet(name: 'x', rows: [['=key', 'id']])),
      '=key,id\r\n',
    );
  });

  test('a text with a separator in it stays text in the CSV copy', () {
    String cell(String value) => exportSheetCsv(
      XlsxSheet(name: 'Users', rows: [
        ['name'],
        [value],
      ]),
    ).substring('name\r\n'.length);
    expect(cell('Anna;=1+1'), "Anna;'=1+1\r\n");
    expect(cell('Anna; "=1+1'), '"Anna; ""\'=1+1"\r\n');
    expect(cell('Anna\r=1+1'), '"Anna\r\'=1+1"\r\n');
    expect(cell('Anna\n@x'), '"Anna\n\'@x"\r\n');
    for (final same in ['Anna; Berta', '+33 6 12 34 56 78', 'Jean-Pierre', 'a - b']) {
      expect(cell(same), '$same\r\n');
    }
  });

  test('names stay unique after Excel\'s 31-character cut', () {
    final sheets = localizeExportSheets(
      [
        const XlsxSheet(name: 'a', rows: []),
        const XlsxSheet(name: 'b', rows: []),
      ],
      ExportLabels(
        sheet: (_) => 'A name far longer than thirty-one characters',
        column: (k) => k,
        about: _about,
      ),
    );
    expect(
      sheets.map((s) => s.name.length),
      everyElement(lessThanOrEqualTo(31)),
    );
    expect(sheets.map((s) => s.name.toLowerCase()).toSet().length, 2);
  });

  test('the About sheet names every sheet with its rows', () {
    final about = exportAboutSheet(
      labels: _about,
      workspaceName: 'Pézenas',
      generatedAt: DateTime(2026, 10, 22, 21),
      timeZone: 'Europe/Paris',
      currency: 'EUR',
      schemaVersion: 540,
      sheets: _sheets,
    );
    expect(about.rows.last, ['book_profiles', 0]);
    expect(
      about.rows.any((r) => r.length == 2 && r[0] == 'Check-ins' && r[1] == 1),
      isTrue,
    );
  });
}

void _valuesTest() {
  test('a stored word reads in the reader\'s language, only in its column, '
      'and the CSV keeps the word', () {
    const sheet = XlsxSheet(
      name: 'Reservations',
      rows: [
        ['id', 'status', 'series_pattern'],
        ['checkedIn', 'checkedIn', 'checkedIn'],
      ],
    );
    final fr = localizeExportSheets(
      [sheet],
      workspaceExportLabels(lookupAppLocalizations(const Locale('fr'))),
    ).single;
    // The id column goes last in the workbook, never in the CSV.
    expect(fr.rows[1], ['Arrivé', 'checkedIn', 'checkedIn']);
    expect(
      exportSheetCsv(sheet).split('\r\n')[1],
      'checkedIn,checkedIn,checkedIn',
    );
  });

  test('a totals row keeps its place and reads in the reader\'s words; '
      'ids go last in their order (#2861)', () {
    final fr = localizeExportSheets(
      [
        const XlsxSheet(
          name: 'Payments',
          totals: 'total',
          rows: [
            ['id', 'member', 'order_id', 'amount'],
            ['p1', 'Anna', 'o1', XlsxAmount(10)],
          ],
        ),
      ],
      workspaceExportLabels(lookupAppLocalizations(const Locale('fr'))),
    ).single;
    expect(fr.totals, 'Total');
    expect(fr.rows[1], ['Anna', const XlsxAmount(10), 'p1', 'o1']);
  });
}

const _about = ExportAboutLabels(
  title: 'About',
  workspace: 'Workspace',
  generatedOn: 'Generated on',
  timeZone: 'Time zone',
  currency: 'Currency',
  schema: 'Schema',
  contents: 'Contents',
  sheet: 'Sheet',
  rows: 'Rows',
  machineCopy: 'CSV copy in data/',
);
