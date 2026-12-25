// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the project pages say for a period, a time, an amount and what is missing, in English and in German: words a
// person reads, in the person's own format, never a sign that has to be explained.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/domain/project_amount.dart';
import 'package:deskilo/features/projects/presentation/project_contacts.dart';
import 'package:deskilo/features/projects/presentation/project_entry_line.dart';
import 'package:deskilo/features/projects/presentation/project_time_words.dart';
import 'package:deskilo/features/projects/presentation/project_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// The format of a person who reads [locale], with amounts in euros.
AppFormat _format(String locale) =>
    AppFormat(locale: locale, currencyCode: 'EUR', clock: ClockPref.h24, weekStart: WeekStartPref.monday);

/// A project of the customer c-1 with the parts a test names.
Project _project({String? customer = 'c-1', String category = 'Design', String? ends, num? hours, num? budget}) => Project(
  id: 'p-1',
  title: 'Website',
  category: category,
  customer: customer,
  starts: '2026-12-13',
  ends: ends,
  hours: hours,
  budget: budget == null ? null : projectAmount(budget),
);

const _contacts = ProjectContacts(customers: {'c-1': 'Atelier Lumi'}, suppliers: {});

/// An amount without the no-break space a language puts before its currency.
String _plain(String text) => text.replaceAll('\u{a0}', ' ');

void main() {
  late AppLocalizations en, de;
  setUpAll(() async {
    await initializeDateFormatting();
    en = await loadAppLocalizations(const Locale('en'));
    de = await loadAppLocalizations(const Locale('de'));
  });
  final british = _format('en_GB'), german = _format('de_DE');

  test('a period is two days, or one day and the word that its end is open', () {
    expect(projectPeriodText(en, british, _project()), '13 Dec 2026, open end');
    expect(projectPeriodText(en, british, _project(ends: '2027-01-20')), '13 Dec 2026 – 20 Jan 2027');
    expect(projectPeriodText(de, german, _project()), '13. Dez. 2026, offenes Ende');
    expect(projectPeriodText(de, german, _project(ends: '2027-01-20')), '13. Dez. 2026 – 20. Jan. 2027');
  });

  test('a time is hours and minutes, never minutes above an hour nor a part of an hour', () {
    for (final (minutes, text) in const [(300, '5 h'), (330, '5 h 30 min'), (45, '45 min'), (0, '0 h'), (61, '1 h 1 min')]) {
      expect(projectTimeText(en, british, minutes), text);
      expect(projectTimeText(de, german, minutes), text);
    }
    expect(projectTimeText(en, british, 60000), '1,000 h');
    expect(projectTimeText(de, german, 60000), '1.000 h');
  });

  test('the time stands out of the hours planned, or beside the word that none are', () {
    expect(projectTimeFigure(en, british, _project(hours: 20), 330), 'Time: 5 h 30 min of 20 h');
    expect(projectTimeFigure(en, british, _project(hours: 7.5), 60), 'Time: 1 h of 7 h 30 min');
    expect(projectTimeFigure(en, british, _project(), 330), 'Time: 5 h 30 min, no planned hours');
    expect(projectTimeFigure(de, german, _project(hours: 20), 330), 'Zeit: 5 h 30 min von 20 h');
    expect(projectTimeFigure(de, german, _project(), 330), 'Zeit: 5 h 30 min, keine Stunden geplant');
  });

  test('the sales stand out of the budget, both with their currency, or beside the word that there is none', () {
    final sales = projectAmount(1478.33);
    expect(
      projectSalesFigure(en, british, _project(budget: 12000), sales),
      'Sales before VAT: €1,478.33 of €12,000.00',
    );
    expect(projectSalesFigure(en, british, _project(), sales), 'Sales before VAT: €1,478.33, no budget');
    expect(
      _plain(projectSalesFigure(de, german, _project(budget: 12000), sales)),
      'Umsatz ohne MwSt.: 1.478,33 € von 12.000,00 €',
    );
    expect(_plain(projectSalesFigure(de, german, _project(), sales)), 'Umsatz ohne MwSt.: 1.478,33 €, kein Budget');
  });

  test('a customer that is missing is said, one whose name could not be read is left out', () {
    expect(projectSummary(en, british, _project(), _contacts), 'Atelier Lumi · Design · 13 Dec 2026, open end');
    expect(projectSummary(en, british, _project(customer: null, category: ''), _contacts), 'No customer · 13 Dec 2026, open end');
    expect(projectSummary(en, british, _project(customer: 'c-9'), _contacts), 'Design · 13 Dec 2026, open end');
    expect(projectSummary(de, german, _project(customer: null), _contacts), 'Kein Kunde · Design · 13. Dez. 2026, offenes Ende');
  });

  test('an entry says its day in the format of the person', () {
    final time = ProjectEntry(
      id: 't-1',
      project: 'p-1',
      kind: ProjectKind.time,
      label: 'Design',
      day: '2026-12-12',
      minutes: 90,
      sell: projectAmount(80),
    );
    expect(projectEntryLine(en, british, null, time, null), '12 Dec 2026 · 1 h 30 min × €80.00 = €120.00');
    expect(_plain(projectEntryLine(de, german, null, time, null)), '12. Dez. 2026 · 1 h 30 min × 80,00 € = 120,00 €');
  });
}
